#!/usr/bin/env python3
"""
Train HalfKA NNUE for XiangqiKit:
Input (9 * 14 * 90 = 11340) -> 256x2 (SCReLU, Int16) -> 16 (Int8) -> 32 -> 1
Optimized with vectorized sparse feature extraction + nn.Embedding for Apple Silicon MPS, CUDA, and CPU.
"""
import argparse
import os
import struct
import time
import numpy as np
import torch
import torch.nn as nn

INPUT_SIZE = 9 * 14 * 90
MAX_PIECES = 32
FT_DIM = 256
L1_DIM = 16
L2_DIM = 32
QA = 255
QB = 64
REC_SIZE = 94


def king_bucket_vec(sq: np.ndarray, is_red: np.ndarray) -> np.ndarray:
    r = np.where(is_red, sq // 9, 9 - (sq // 9))
    c = sq % 9
    pr = np.clip(r - 7, 0, 2)
    pc = np.clip(c - 3, 0, 2)
    return np.where(sq < 0, 4, pr * 3 + pc)


def extract_batch_features(raw_batch: np.ndarray):
    """
    Vectorized extraction of HalfKA sparse feature indices for a batch of 94-byte records.
    Returns (us_idx, them_idx, scores_stm, outcomes_stm).
    """
    bsz = len(raw_batch)
    boards = raw_batch[:, :90]
    sides = raw_batch[:, 90]
    scores = raw_batch[:, 91:93].copy().view(np.int16).reshape(-1).astype(np.float32)
    outcomes = raw_batch[:, 93].copy().view(np.int8).astype(np.float32)

    is_red_stm = sides == 0
    has_rk = (boards == 1).any(axis=1)
    has_bk = (boards == 8).any(axis=1)
    rk = np.where(has_rk, np.argmax(boards == 1, axis=1), -1)
    bk = np.where(has_bk, np.argmax(boards == 8, axis=1), -1)

    us_bucket = king_bucket_vec(np.where(is_red_stm, rk, bk), is_red_stm)
    them_bucket = king_bucket_vec(np.where(is_red_stm, bk, rk), ~is_red_stm)

    row_idx, sq_idx = np.nonzero(boards)
    codes = boards[row_idx, sq_idx].astype(np.int32)
    row_is_red = is_red_stm[row_idx]

    flipped_sq = (9 - (sq_idx // 9)) * 9 + (sq_idx % 9)
    orig_plane = codes - 1
    flipped_plane = np.where(codes <= 7, codes + 7, codes - 7) - 1

    u_plane = np.where(row_is_red, orig_plane, flipped_plane)
    u_sq = np.where(row_is_red, sq_idx, flipped_sq)
    t_plane = np.where(row_is_red, flipped_plane, orig_plane)
    t_sq = np.where(row_is_red, flipped_sq, sq_idx)

    u_feat = (us_bucket[row_idx] * 14 + u_plane) * 90 + u_sq
    t_feat = (them_bucket[row_idx] * 14 + t_plane) * 90 + t_sq

    counts = np.bincount(row_idx, minlength=bsz)
    starts = np.cumsum(counts) - counts
    slot = np.arange(len(row_idx)) - starts[row_idx]
    mask = slot < MAX_PIECES

    us_idx = np.full((bsz, MAX_PIECES), INPUT_SIZE, dtype=np.int64)
    them_idx = np.full((bsz, MAX_PIECES), INPUT_SIZE, dtype=np.int64)
    us_idx[row_idx[mask], slot[mask]] = u_feat[mask]
    them_idx[row_idx[mask], slot[mask]] = t_feat[mask]

    score_stm = np.where(is_red_stm, scores, -scores).astype(np.float32)
    outcome_stm = (outcomes + 1.0) * 0.5
    outcome_stm = np.where(is_red_stm, outcome_stm, 1.0 - outcome_stm).astype(np.float32)

    return us_idx, them_idx, score_stm, outcome_stm


class XiangqiNNUE(nn.Module):
    def __init__(self):
        super().__init__()
        self.ft = nn.Embedding(INPUT_SIZE + 1, FT_DIM, padding_idx=INPUT_SIZE)
        self.ft_bias = nn.Parameter(torch.zeros(FT_DIM))
        nn.init.normal_(self.ft.weight, mean=0.0, std=0.05)
        with torch.no_grad():
            self.ft.weight[INPUT_SIZE].zero_()
        self.l1 = nn.Linear(FT_DIM * 2, L1_DIM)
        self.l2 = nn.Linear(L1_DIM, L2_DIM)
        self.out = nn.Linear(L2_DIM, 1)

    def forward(self, us_idx, them_idx):
        u = torch.clamp(self.ft(us_idx).sum(dim=1) + self.ft_bias, 0.0, 1.0) ** 2
        t = torch.clamp(self.ft(them_idx).sum(dim=1) + self.ft_bias, 0.0, 1.0) ** 2
        h = torch.cat([u, t], dim=-1)
        h = torch.clamp(self.l1(h), 0.0, 1.0)
        h = torch.clamp(self.l2(h), 0.0, 1.0)
        return self.out(h).squeeze(-1) * 400.0

    def clamp_weights_(self):
        """Keep weights inside exact Int16/Int8 quantization bounds so export matches training."""
        max_w8 = 127.0 / QB
        max_w16 = 32767.0 / QA
        with torch.no_grad():
            self.ft.weight.clamp_(-max_w16, max_w16)
            self.ft.weight[INPUT_SIZE].zero_()
            self.ft_bias.clamp_(-max_w16, max_w16)
            self.l1.weight.clamp_(-max_w8, max_w8)
            self.l2.weight.clamp_(-max_w8, max_w8)
            self.out.weight.clamp_(-max_w8, max_w8)


def export_nnue(model: XiangqiNNUE, out_path: str):
    out_dir = os.path.dirname(os.path.abspath(out_path))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    ft_w = np.clip(
        np.round(model.ft.weight[:INPUT_SIZE].detach().cpu().numpy() * QA), -32767, 32767
    ).astype(np.int16)
    ft_b = np.clip(
        np.round(model.ft_bias.detach().cpu().numpy() * QA), -32767, 32767
    ).astype(np.int16)
    l1_w = np.clip(np.round(model.l1.weight.detach().cpu().numpy().T * QB), -127, 127).astype(np.int8)
    l1_b = np.round(model.l1.bias.detach().cpu().numpy() * QA * QB).astype(np.int32)
    l2_w = np.clip(np.round(model.l2.weight.detach().cpu().numpy().T * QB), -127, 127).astype(np.int8)
    l2_b = np.round(model.l2.bias.detach().cpu().numpy() * QA * QB).astype(np.int32)
    out_w = np.clip(np.round(model.out.weight.detach().cpu().numpy().reshape(-1) * QB), -127, 127).astype(np.int8)
    out_b = np.round(model.out.bias.detach().cpu().numpy().reshape(-1)[0] * QA * QB).astype(np.int32)

    tmp_path = out_path + ".tmp"
    with open(tmp_path, "wb") as f:
        f.write(struct.pack("<IIIII", 0x4E4E5158, 1, FT_DIM, L1_DIM, L2_DIM))
        f.write(ft_w.tobytes())
        f.write(ft_b.tobytes())
        f.write(l1_w.tobytes())
        f.write(l1_b.tobytes())
        f.write(l2_w.tobytes())
        f.write(l2_b.tobytes())
        f.write(out_w.tobytes())
        f.write(struct.pack("<i", int(out_b)))
    os.replace(tmp_path, out_path)
    print(f"Exported quantized NNUE weights to {out_path} ({os.path.getsize(out_path):,} bytes)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--out", default="Packages/XiangqiKit/Sources/XiangqiEngine/Resources/xiangqi.nnue")
    ap.add_argument("--epochs", type=int, default=10)
    ap.add_argument("--batch-size", type=int, default=1024)
    ap.add_argument("--lr", type=float, default=1e-3)
    ap.add_argument("--lam", type=float, default=0.75)
    args = ap.parse_args()

    device = "mps" if torch.backends.mps.is_available() else ("cuda" if torch.cuda.is_available() else "cpu")
    file_size = os.path.getsize(args.data)
    total_n = file_size // REC_SIZE
    if total_n == 0:
        raise SystemExit(f"Error: No records found in {args.data}")

    raw_mm = np.memmap(args.data, dtype=np.uint8, mode="r", shape=(total_n, REC_SIZE))
    print(f"Using device: {device} | Dataset: {total_n:,} positions | Batch: {args.batch_size}")

    model = XiangqiNNUE().to(device)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-5)
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=max(1, args.epochs), eta_min=args.lr * 0.1)

    rng = np.random.default_rng(42)
    bsz = args.batch_size
    num_batches = (total_n + bsz - 1) // bsz

    for epoch in range(1, args.epochs + 1):
        t0 = time.time()
        perm = rng.permutation(total_n)
        total_loss = 0.0
        seen = 0

        for b_idx in range(num_batches):
            start = b_idx * bsz
            end = min(total_n, start + bsz)
            batch_raw = raw_mm[perm[start:end]]
            us_np, them_np, sc_np, out_np = extract_batch_features(batch_raw)

            us_t = torch.from_numpy(us_np).to(device, non_blocking=True)
            them_t = torch.from_numpy(them_np).to(device, non_blocking=True)
            score_t = torch.from_numpy(sc_np).to(device, non_blocking=True)
            outcome_t = torch.from_numpy(out_np).to(device, non_blocking=True)

            pred = model(us_t, them_t)
            pred_p = torch.sigmoid(pred / 300.0)
            target_p = args.lam * torch.sigmoid(score_t / 300.0) + (1.0 - args.lam) * outcome_t
            loss = torch.mean((pred_p - target_p) ** 2)

            opt.zero_grad(set_to_none=True)
            loss.backward()
            opt.step()
            model.clamp_weights_()

            n_cur = end - start
            total_loss += float(loss.item()) * n_cur
            seen += n_cur

        scheduler.step()
        elapsed = time.time() - t0
        lr_now = scheduler.get_last_lr()[0]
        print(
            f"Epoch {epoch}/{args.epochs} loss={total_loss / max(1, seen):.6f} "
            f"lr={lr_now:.2e} ({elapsed:.1f}s, {seen / max(0.001, elapsed):,.0f} pos/s)",
            flush=True,
        )

    export_nnue(model, args.out)


if __name__ == "__main__":
    main()
