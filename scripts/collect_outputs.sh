#!/bin/bash
# 编译完成后收集产物到 $NX569_ROOT/backup/out（并生成 zip 的 md5/sha256）
# 用法: bash scripts/collect_outputs.sh
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
SRC="$ROOT/ws/out/target/product/nx569j"
DST="$ROOT/backup/out"
mkdir -p "$DST"
FOUND=0
for f in "$SRC"/lineage-*.zip "$SRC"/boot.img "$SRC"/recovery.img "$SRC"/system.img; do
  [ -f "$f" ] || continue
  cp -v "$f" "$DST"/ && FOUND=$((FOUND+1))
done
for z in "$DST"/lineage-*.zip; do
  [ -f "$z" ] || continue
  (cd "$DST" && md5sum "$(basename "$z")" > "$(basename "$z").md5" && sha256sum "$(basename "$z")" > "$(basename "$z").sha256")
done
[ "$FOUND" -gt 0 ] && { echo; echo "✅ 已复制 $FOUND 个产物到 $DST"; ls -lh "$DST" | tail -8; } || echo "❌ 未找到产物，检查 $SRC"
