#!/bin/bash
# 对已同步的源码树应用编译必需的修复（幂等，可重复执行）：
#   1. 内核 dtc yylloc 多重定义（Ubuntu 24.04 GCC 13 默认 -fno-common）
#   2. ws/twrp 目录标记 .find-ignore（避免 LOS16 的 soong 扫描到 TWRP 树报模块重复定义）
#   3. chromium-webview 4 个架构的 webview.apk 实际拉取 Git LFS 对象（否则是 134 字节指针文件，
#      OTA 打包时 signapk 报 zip END header not found）
#
# 用法: bash scripts/apply_source_fixes.sh
set -e
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
export NX569_ROOT="$ROOT"
RUN() { env -u LD_PRELOAD -u LD_LIBRARY_PATH "$@"; }

[ -d "$WS" ] || { echo "[ERR] 工作区不存在: $WS，请先运行 scripts/sync_source.sh"; exit 1; }

echo "=== [1/3] 内核 dtc yylloc 修复 ==="
KERNEL_DTC="$WS/kernel/nubia/msm8976/scripts/dtc/dtc-lexer.lex.c_shipped"
if [ -f "$KERNEL_DTC" ]; then
  if grep -q '^YYLTYPE yylloc;' "$KERNEL_DTC"; then
    sed -i 's/^YYLTYPE yylloc;/extern YYLTYPE yylloc;/' "$KERNEL_DTC"
    echo "[PATCH] 已修复 $KERNEL_DTC"
  else
    echo "[OK] 已修复过或格式不同: $(grep -n 'yylloc;' "$KERNEL_DTC" | head -1)"
  fi
else
  echo "[WARN] 未找到 $KERNEL_DTC（内核仓库未同步？）"
fi

echo "=== [2/3] ws/twrp/.find-ignore ==="
if [ -d "$WS/twrp" ]; then
  touch "$WS/twrp/.find-ignore"
  echo "[OK] 已创建 $WS/twrp/.find-ignore（LOS16 soong 会跳过该目录）"
else
  echo "[INFO] 没有 ws/twrp 目录，跳过"
fi

echo "=== [3/3] chromium-webview Git LFS 拉取 ==="
if ! command -v git-lfs >/dev/null 2>&1; then
  echo "[WARN] 未安装 git-lfs，跳过。请先 sudo apt-get install -y git-lfs 后重跑"
else
  for arch in arm64 arm x86_64 x86; do
    D="$WS/external/chromium-webview/prebuilt/$arch"
    [ -d "$D" ] || { echo "[INFO] 缺少 $D，跳过"; continue; }
    SIZE=$(stat -c%s "$D/webview.apk" 2>/dev/null || echo 0)
    if [ "$SIZE" -gt 1000000 ]; then
      echo "[OK] $arch/webview.apk 已是完整 APK ($SIZE bytes)"
    else
      echo "[PULL] $arch/webview.apk 是 LFS 指针 ($SIZE bytes)，执行 git lfs pull ..."
      (cd "$D" && RUN git -c http.sslCAInfo=/etc/ssl/certs/ca-certificates.crt lfs pull)
      SIZE=$(stat -c%s "$D/webview.apk" 2>/dev/null || echo 0)
      [ "$SIZE" -gt 1000000 ] || { echo "[ERR] $arch/webview.apk 拉取失败 (仍为 $SIZE bytes)"; exit 1; }
      echo "[OK] $arch/webview.apk 已下载 ($SIZE bytes)"
    fi
  done
fi

echo
echo "✅ 源码修复已全部应用"
