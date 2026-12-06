#!/usr/bin/env python3
"""
Train HalfKA NNUE for XiangqiKit:
Input (9 * 14 * 90 = 11340) -> 256x2 (SCReLU, Int16) -> 16 (Int8) -> 32 -> 1
Supports Apple Silicon MPS, CUDA, and CPU.
"""
import argparse
import os
import struct
import numpy as np
import torch
import torch.nn as nn
from torch.utils.data import Dataset, DataLoader

INPUT_SIZE = 9 * 14 * 90
FT_DIM = 256
L1_DIM = 16
L2_DIM = 32
QA = 255
QB = 64


def king_bucket(sq: int, is_red: bool) -> int:
    if sq < 0:
        return 4
    r = (sq // 9) if is_red else (9 - (sq // 9))
    c = sq % 9
    pr = max(0, min(2, r - 7))
    pc = max(0, min(2, c - 3))
    return pr * 3 + pc


class XiangqiBinDataset(Dataset):
    def __init__(self, path: str):
        raw = np.fromfile(path, dtype=np.uint8)
        rec_size = 94
        n = len(raw) // rec_size
        raw = raw[: n * rec_size].reshape(n, rec_size)
        self.boards = raw[:, :90]
        self.sides = raw[:, 90]
        self.scores = raw[:, 91:93].view(np.int16).reshape(-1).astype(np.float32)
        self.outcomes = raw[:, 93].view(np.int8).astype(np.float32)

    def __len__(self):
        return len(self.boards)

    def __getitem__(self, idx):
        b = self.boards[idx]
        side = int(self.sides[idx])
        rk = int(np.argmax(b == 1)) if np.any(b == 1) else -1
        bk = int(np.argmax(b == 8)) if np.any(b == 8) else -1

        us_bucket = king_bucket(rk if side == 0 else bk, side == 0)
        them_bucket = king_bucket(bk if side == 0 else rk, side != 0)

        us_feats = []
        them_feats = []
        nz = np.nonzero(b)[0]
        for s in nz:
            s = int(s)
            code = int(b[s])
            # us perspective
            if side == 0:
                u_plane = code - 1
                u_sq = s
                t_plane = (code + 7 if code <= 7 else code - 7) - 1
                t_sq = (9 - (s // 9)) * 9 + (s % 9)
            else:
                u_plane = (code + 7 if code <= 7 else code - 7) - 1
                u_sq = (9 - (s // 9)) * 9 + (s % 9)
                t_plane = code - 1
                t_sq = s
            us_feats.append((us_bucket * 14 + u_plane) * 90 + u_sq)
            them_feats.append((them_bucket * 14 + t_plane) * 90 + t_sq)

        us_vec = np.zeros(INPUT_SIZE, dtype=np.float32)
        them_vec = np.zeros(INPUT_SIZE, dtype=np.float32)
        us_vec[us_feats] = 1.0
        them_vec[them_feats] = 1.0

        score_stm = self.scores[idx] if side == 0 else -self.scores[idx]
        outcome_stm = (self.outcomes[idx] + 1.0) * 0.5
        if side == 1:
            outcome_stm = 1.0 - outcome_stm
        return us_vec, them_vec, np.float32(score_stm), np.float32(outcome_stm)


class XiangqiNNUE(nn.Module):
    def __init__(self):
        super().__init__()
        self.ft = nn.Linear(INPUT_SIZE, FT_DIM)
        self.l1 = nn.Linear(FT_DIM * 2, L1_DIM)
        self.l2 = nn.Linear(L1_DIM, L2_DIM)
        self.out = nn.Linear(L2_DIM, 1)

    def forward(self, us_x, them_x):
        u = torch.clamp(self.ft(us_x), 0.0, 1.0) ** 2
        t = torch.clamp(self.ft(them_x), 0.0, 1.0) ** 2
        h = torch.cat([u, t], dim=-1)
        h = torch.clamp(self.l1(h), 0.0, 1.0)
        h = torch.clamp(self.l2(h), 0.0, 1.0)
        return self.out(h).squeeze(-1) * 400.0


def export_nnue(model: XiangqiNNUE, out_path: str):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    ft_w = np.clip(np.round(model.ft.weight.detach().cpu().numpy().T * QA), -32767, 32767).astype(np.int16)
    ft_b = np.clip(np.round(model.ft.bias.detach().cpu().numpy() * QA), -32767, 32767).astype(np.int16)
    l1_w = np.clip(np.round(model.l1.weight.detach().cpu().numpy().T * QB), -127, 127).astype(np.int8)
    l1_b = np.round(model.l1.bias.detach().cpu().numpy() * QA * QB).astype(np.int32)
    l2_w = np.clip(np.round(model.l2.weight.detach().cpu().numpy().T * QB), -127, 127).astype(np.int8)
    l2_b = np.round(model.l2.bias.detach().cpu().numpy() * QA * QB).astype(np.int32)
    out_w = np.clip(np.round(model.out.weight.detach().cpu().numpy().reshape(-1) * QB), -127, 127).astype(np.int8)
    out_b = np.round(model.out.bias.detach().cpu().numpy().reshape(-1)[0] * QA * QB).astype(np.int32)

    with open(out_path, "wb") as f:
        f.write(struct.pack("<IIIII", 0x4E4E5158, 1, FT_DIM, L1_DIM, L2_DIM))
        f.write(ft_w.tobytes())
        f.write(ft_b.tobytes())
        f.write(l1_w.tobytes())
        f.write(l1_b.tobytes())
        f.write(l2_w.tobytes())
        f.write(l2_b.tobytes())
        f.write(out_w.tobytes())
        f.write(struct.pack("<i", int(out_b)))
    print(f"Exported quantized NNUE weights to {out_path}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--out", default="XiangqiKit/Sources/XiangqiEngine/Resources/xiangqi.nnue")
    ap.add_argument("--epochs", type=int, default=10)
    ap.add_argument("--batch-size", type=int, default=512)
    ap.add_argument("--lr", type=float, default=1e-3)
    ap.add_argument("--lam", type=float, default=0.75)
    args = ap.parse_args()

    device = "mps" if torch.backends.mps.is_available() else ("cuda" if torch.cuda.is_available() else "cpu")
    print(f"Using device: {device}")

    ds = XiangqiBinDataset(args.data)
    dl = DataLoader(ds, batch_size=args.batch_size, shuffle=True, num_workers=0)
    model = XiangqiNNUE().to(device)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-5)

    for epoch in range(1, args.epochs + 1):
        total_loss = 0.0
        for us_x, them_x, score, outcome in dl:
            us_x, them_x = us_x.to(device), them_x.to(device)
            score, outcome = score.to(device), outcome.to(device)
            pred = model(us_x, them_x)
            pred_p = torch.sigmoid(pred / 300.0)
            target_p = args.lam * torch.sigmoid(score / 300.0) + (1.0 - args.lam) * outcome
            loss = torch.mean((pred_p - target_p) ** 2)
            opt.zero_grad()
            loss.backward()
            opt.step()
            total_loss += float(loss.item()) * len(score)
        print(f"Epoch {epoch}/{args.epochs} loss={total_loss / max(1, len(ds)):.6f}")

    export_nnue(model, args.out)


if __name__ == "__main__":
    main()
