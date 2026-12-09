#!/usr/bin/env python3
"""
Relabel XiangqiKit 94-byte training records (.bin) using Pikafish UCI engine.
Converts each board to Xiangqi FEN, scores in parallel with Pikafish, and writes
a new 94-byte .bin file ready for Training/train_nnue.py.
Supports periodic disk checkpointing and automatic resume via <output>.tmp + <output>.done.npy.
"""
import argparse
import os
import re
import struct
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import numpy as np

REC_SIZE = 94
CODE_TO_CHAR = [
    "",   # 0: empty
    "K",  # 1: Red King
    "A",  # 2: Red Advisor
    "B",  # 3: Red Elephant
    "N",  # 4: Red Horse
    "R",  # 5: Red Rook
    "C",  # 6: Red Cannon
    "P",  # 7: Red Pawn
    "k",  # 8: Black King
    "a",  # 9: Black Advisor
    "b",  # 10: Black Elephant
    "n",  # 11: Black Horse
    "r",  # 12: Black Rook
    "c",  # 13: Black Cannon
    "p",  # 14: Black Pawn
]

SCORE_RE = re.compile(r"score\s+(cp|mate)\s+(-?\d+)")


def board_to_fen(sq: np.ndarray, side: int) -> str:
    ranks = []
    for r in range(10):
        empty = 0
        row_chars = []
        base = r * 9
        for c in range(9):
            code = int(sq[base + c])
            if code == 0:
                empty += 1
            else:
                if empty:
                    row_chars.append(str(empty))
                    empty = 0
                row_chars.append(CODE_TO_CHAR[code])
        if empty:
            row_chars.append(str(empty))
        ranks.append("".join(row_chars))
    turn = "w" if side == 0 else "b"
    return f"{'/'.join(ranks)} {turn} - - 0 1"


class PikafishWorker:
    def __init__(self, engine_path: str, eval_file: str | None, hash_mb: int = 16):
        engine_dir = os.path.dirname(os.path.abspath(engine_path))
        self.proc = subprocess.Popen(
            [os.path.abspath(engine_path)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
            cwd=engine_dir,
        )
        self._send("uci")
        self._wait_for("uciok")
        self._send("setoption name Threads value 1")
        self._send(f"setoption name Hash value {hash_mb}")
        if eval_file:
            self._send(f"setoption name EvalFile value {os.path.abspath(eval_file)}")
        self._send("isready")
        self._wait_for("readyok")

    def _send(self, cmd: str):
        assert self.proc.stdin is not None
        self.proc.stdin.write(cmd + "\n")
        self.proc.stdin.flush()

    def _wait_for(self, token: str):
        assert self.proc.stdout is not None
        for line in self.proc.stdout:
            if line.strip().startswith(token):
                return
        raise RuntimeError(f"Pikafish exited unexpectedly while waiting for '{token}'")

    def score_fen(self, fen: str, go_cmd: str) -> int | None:
        assert self.proc.stdout is not None
        self._send(f"position fen {fen}")
        self._send(go_cmd)
        last_cp: int | None = None
        for line in self.proc.stdout:
            s = line.strip()
            if s.startswith("info "):
                m = SCORE_RE.search(s)
                if m:
                    kind, val = m.group(1), int(m.group(2))
                    if kind == "cp":
                        last_cp = max(-30000, min(30000, val))
                    else:
                        last_cp = 29000 if val > 0 else -29000
            elif s.startswith("bestmove"):
                break
        return last_cp

    def close(self):
        try:
            self._send("quit")
            self.proc.wait(timeout=3)
        except Exception:
            self.proc.kill()


def save_done_flags(done_path: str, done_flags: np.ndarray):
    tmp = done_path + ".tmp"
    with open(tmp, "wb") as f:
        np.save(f, done_flags)
    os.replace(tmp, done_path)


def main():
    ap = argparse.ArgumentParser(description="Relabel XiangqiKit .bin positions using Pikafish")
    ap.add_argument("--engine", default="Training/pikafish/pikafish", help="Path to pikafish binary")
    ap.add_argument("--eval-file", default=None, help="Path to pikafish.nnue (auto-detected next to engine if omitted)")
    ap.add_argument("--input", nargs="+", default=["Training/gen1.bin"], help="Input .bin file(s)")
    ap.add_argument("--output", default="Training/pikafish_labeled.bin", help="Output .bin path")
    ap.add_argument("--nodes", type=int, default=8000, help="Pikafish nodes per position (ignored if --depth is set)")
    ap.add_argument("--depth", type=int, default=None, help="Optional fixed search depth instead of --nodes")
    ap.add_argument("--workers", type=int, default=8, help="Number of parallel Pikafish processes")
    ap.add_argument("--hash", type=int, default=16, help="Hash MB per Pikafish process")
    ap.add_argument("--limit", type=int, default=None, help="Optional max positions to process (for quick test)")
    ap.add_argument("--checkpoint-sec", type=int, default=60, help="Flush checkpoint interval in seconds")
    args = ap.parse_args()

    if not os.path.isfile(args.engine):
        sys.exit(f"Error: Pikafish binary not found at '{args.engine}'")

    eval_file = args.eval_file
    if eval_file is None:
        candidate = os.path.join(os.path.dirname(os.path.abspath(args.engine)), "pikafish.nnue")
        if os.path.isfile(candidate):
            eval_file = candidate

    input_chunks = []
    total = 0
    for p in args.input:
        fsize = os.path.getsize(p)
        n = fsize // REC_SIZE
        if n > 0:
            input_chunks.append((p, n))
            total += n
    if args.limit is not None:
        total = min(total, args.limit)
    if total == 0:
        sys.exit("Error: No records found in input file(s).")

    out_dir = os.path.dirname(os.path.abspath(args.output))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)

    tmp_out = args.output + ".tmp"
    done_path = args.output + ".done.npy"
    expected_bytes = total * REC_SIZE

    resuming = (
        os.path.isfile(tmp_out)
        and os.path.getsize(tmp_out) == expected_bytes
        and os.path.isfile(done_path)
    )

    if resuming:
        done_flags = np.load(done_path)
        if len(done_flags) != total:
            resuming = False

    if resuming:
        records = np.memmap(tmp_out, dtype=np.uint8, mode="r+", shape=(total, REC_SIZE))
        already_done = int(done_flags.sum())
        print(f"Resuming from checkpoint: {already_done:,}/{total:,} already labeled.")
    else:
        records = np.memmap(tmp_out, dtype=np.uint8, mode="w+", shape=(total, REC_SIZE))
        written = 0
        for p, n in input_chunks:
            if written >= total:
                break
            take = min(n, total - written)
            src = np.memmap(p, dtype=np.uint8, mode="r", shape=(n, REC_SIZE))
            records[written : written + take] = src[:take]
            written += take
        records.flush()
        done_flags = np.zeros(total, dtype=np.uint8)
        save_done_flags(done_path, done_flags)
        already_done = 0

    go_cmd = f"go depth {args.depth}" if args.depth is not None else f"go nodes {args.nodes}"
    print(f"Loaded {total:,} positions from {args.input}")
    print(f"Engine: {args.engine} | EvalFile: {eval_file or '(default)'} | {args.workers} workers | '{go_cmd}'")

    done_count = already_done
    done_lock = threading.Lock()
    start_time = time.time()
    last_ckpt_time = start_time
    session_start_done = already_done

    def process_slice(start_idx: int, end_idx: int):
        nonlocal done_count, last_ckpt_time
        worker = PikafishWorker(args.engine, eval_file, hash_mb=args.hash)
        local_done = 0
        try:
            for idx in range(start_idx, end_idx):
                if done_flags[idx]:
                    continue
                rec = records[idx]
                side = int(rec[90])
                fen = board_to_fen(rec[:90], side)
                stm_cp = worker.score_fen(fen, go_cmd)
                if stm_cp is not None:
                    red_cp = stm_cp if side == 0 else -stm_cp
                    red_cp = max(-30000, min(30000, red_cp))
                    b0, b1 = struct.pack("<h", red_cp)
                    rec[91] = b0
                    rec[92] = b1
                done_flags[idx] = 1
                local_done += 1
                if local_done >= 200:
                    now = time.time()
                    need_ckpt = False
                    with done_lock:
                        done_count += local_done
                        cur = done_count
                        if now - last_ckpt_time >= args.checkpoint_sec:
                            last_ckpt_time = now
                            need_ckpt = True
                    local_done = 0
                    if need_ckpt:
                        records.flush()
                        save_done_flags(done_path, done_flags)
                    elapsed = max(0.001, now - start_time)
                    session_done = cur - session_start_done
                    rate = session_done / elapsed
                    eta_min = (total - cur) / max(1e-6, rate) / 60.0
                    print(
                        f"\rProgress: {cur:,}/{total:,} ({cur * 100.0 / total:.1f}%) | "
                        f"{rate:.1f} pos/s | ETA: {eta_min:.1f} min",
                        end="",
                        flush=True,
                    )
            if local_done:
                with done_lock:
                    done_count += local_done
        finally:
            worker.close()

    workers = max(1, min(args.workers, total))
    step = (total + workers - 1) // workers
    ranges = [(i * step, min(total, (i + 1) * step)) for i in range(workers) if i * step < total]

    with ThreadPoolExecutor(max_workers=len(ranges)) as ex:
        futs = [ex.submit(process_slice, a, b) for a, b in ranges]
        for f in futs:
            f.result()

    records.flush()
    del records

    elapsed = time.time() - start_time
    session_done = done_count - session_start_done
    print(
        f"\nDone relabeling {total:,} positions in {elapsed / 60.0:.1f} min "
        f"({session_done / max(0.001, elapsed):.1f} pos/s)."
    )

    os.replace(tmp_out, args.output)
    if os.path.isfile(done_path):
        os.remove(done_path)
    print(f"Saved {args.output} ({os.path.getsize(args.output):,} bytes)")


if __name__ == "__main__":
    main()
