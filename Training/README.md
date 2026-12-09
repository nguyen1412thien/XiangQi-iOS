# Huấn luyện NNUE cho XiangqiKit trên Mac (Apple Silicon MPS)

Vòng lặp tăng Elo (Gen 1 → Gen 2 → Gen 3):

1. **Sinh dữ liệu tự đấu đa luồng (`datagen`)**:
   ```bash
   swift run --package-path Packages/XiangqiKit --scratch-path build/spm -c release xqtool datagen --games 5000 --depth 6 --threads 8 --out Training/gen1.bin
   ```

2. **Huấn luyện PyTorch trên GPU Apple Silicon (`mps`) & xuất `xiangqi.nnue`**:
   ```bash
   python3 Training/train_nnue.py --data Training/gen1.bin --epochs 15 --out Packages/XiangqiKit/Sources/XiangqiEngine/Resources/xiangqi.nnue
   ```

3. **Kiểm chứng sức mạnh bằng `selfplay` hoặc `fastchess` (qua `xqtool uci`)**:
   ```bash
   swift run --package-path Packages/XiangqiKit --scratch-path build/spm -c release xqtool selfplay --games 100 --nodes 25000 --threads 2
   ```
   *(Lặp lại bước 1–3 cho Gen 2, Gen 3 với `xiangqi.nnue` đã được nhúng tự động trong `Bundle.module` để nâng Elo lên 3000+.)*
