#!/bin/bash
set -e

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

DEPTH="${DEPTH:-4}"
PARTS=10
GAMES_PER_PART=15500
PIKA_BIN="Training/pikafish/pikafish"
PIKA_NET="Training/pikafish/pikafish.nnue"
POOL_BIN="Training/pool_10m_d${DEPTH}.bin"
LABELED_BIN="Training/pikafish_10m_d${DEPTH}_labeled.bin"
NNUE_OUT="Packages/XiangqiKit/Sources/XiangqiEngine/Resources/xiangqi.nnue"
SPM_SCRATCH="build/spm"
PYTHON="Training/.venv/bin/python3"

if [ ! -x "$PIKA_BIN" ] || [ ! -s "$PIKA_NET" ]; then
  echo "❌ Thiếu Pikafish tại $PIKA_BIN hoặc $PIKA_NET."
  echo "   Hãy đặt pikafish và pikafish.nnue vào Training/pikafish/ trước khi chạy."
  exit 1
fi

echo "=================================================="
echo "🌙 PIPELINE 10 TRIỆU THẾ CỜ (DEPTH $DEPTH) + PIKAFISH + MPS"
echo "=================================================="

echo "[1/4] Biên dịch xqtool bản Release (incremental NNUE)..."
swift build --package-path Packages/XiangqiKit --scratch-path "$SPM_SCRATCH" -c release --product xqtool

echo "[2/4] Sinh ~10 triệu thế cờ ($PARTS đợt x $GAMES_PER_PART ván | Depth $DEPTH)..."
if [ ! -s "$POOL_BIN" ]; then
  for i in $(seq 1 "$PARTS"); do
    PART_OUT="Training/pool_10m_d${DEPTH}_part${i}.bin"
    if [ -s "$PART_OUT" ]; then
      echo "  ⏭️ Đợt $i/$PARTS: đã có $PART_OUT, bỏ qua."
      continue
    fi
    echo "  🚀 Đợt $i/$PARTS ($GAMES_PER_PART ván, Depth $DEPTH)..."
    rm -f "${PART_OUT}.tmp"
    caffeinate -i "$SPM_SCRATCH/release/xqtool" datagen \
      --games "$GAMES_PER_PART" --depth "$DEPTH" --threads 8 --out "${PART_OUT}.tmp"
    mv "${PART_OUT}.tmp" "$PART_OUT"
  done
  cat Training/pool_10m_d${DEPTH}_part*.bin > "${POOL_BIN}.tmp"
  mv "${POOL_BIN}.tmp" "$POOL_BIN"
  rm -f Training/pool_10m_d${DEPTH}_part*.bin
  echo "  ✅ Đã gộp xong $POOL_BIN ($(ls -lh "$POOL_BIN" | awk '{print $5}')) và dọn các file part tạm."
else
  echo "  ⏭️ Đã có $POOL_BIN, bỏ qua bước sinh dữ liệu."
fi

echo "[3/4] Chấm điểm bằng Pikafish (8 luồng, 8000 nodes/thế)..."
if [ ! -s "$LABELED_BIN" ]; then
  caffeinate -i "$PYTHON" -u Training/relabel_pikafish.py \
    --engine "$PIKA_BIN" \
    --eval-file "$PIKA_NET" \
    --input "$POOL_BIN" \
    --output "$LABELED_BIN" \
    --nodes 8000 \
    --workers 8
else
  echo "  ⏭️ Đã có $LABELED_BIN, bỏ qua bước chấm điểm."
fi

echo "[4/4] Huấn luyện 6 epochs trên Apple Silicon MPS..."
caffeinate -i "$PYTHON" -u Training/train_nnue.py \
  --data "$LABELED_BIN" \
  --epochs 6 \
  --batch-size 1024 \
  --lam 1.0 \
  --out "$NNUE_OUT"

cp "$NNUE_OUT" "Training/xiangqi_pikafish_10m_d${DEPTH}.nnue"

echo "=================================================="
echo "🎉 HOÀN TẤT TOÀN BỘ! Model mới đã sẵn sàng tại:"
echo "   $NNUE_OUT"
echo "=================================================="
