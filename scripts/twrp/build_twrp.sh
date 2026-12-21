#!/bin/bash
# TWRP recovery 编译脚本 — LineageOS 设备树 + TWRP 9.0 最小树
# 完整 TWRP 编译修复见: https://github.com/gaungdan/android_device_nubia_nx569j_twrp
# 用法: bash scripts/twrp/build_twrp.sh [线程数,默认4]
set -o pipefail
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
T="$ROOT/ws/twrp"
JOBS=${1:-4}
LOG="$ROOT/logs/twrp_build_$(date +%Y%m%d_%H%M%S).log"
export NX569_ROOT="$ROOT"

[ -d "$T/.repo" ] || { echo "[ERR] TWRP 树不存在: $T（参考 docs/TWRP.md 同步）"; exit 1; }
mkdir -p "$ROOT/logs"
cd "$T" || exit 1

# 干净 PATH（避免 Windows 路径污染内核 Makefile）
unset LD_PRELOAD LD_LIBRARY_PATH
export PATH="$ROOT/tools/shims:$ROOT/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export JAVA_HOME="$ROOT/tools/jdk8"
export PATH="$JAVA_HOME/bin:$PATH"
export LC_ALL=C
export USE_CCACHE=1
export CCACHE_DIR="$ROOT/ws/ccache"
# libtinfo5: AOSP 预编译 clang 需要 libtinfo.so.5 (Ubuntu 24.04 只有 v6)
export LD_LIBRARY_PATH="$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu"
export TMPDIR="$ROOT/ws/tmp"
mkdir -p "$TMPDIR"
# TWRP 精简树标准姿势: 跳过 recovery 无关的缺失依赖模块(如 unittests)
export ALLOW_MISSING_DEPENDENCIES=true

# 应用设备树 TWRP 适配（幂等）
bash "$ROOT/scripts/twrp/apply_twrp_patch.sh"

{ echo "=============================================="
echo " 日志: $LOG"
echo " java: $(java -version 2>&1 | head -1)"
echo " 并发: $JOBS 线程 (nice 19 / ionice idle)"
echo " 开始: $(date '+%F %T')"
echo "=============================================="; } | tee -a "$LOG"

nice -n 19 ionice -c 3 bash -c "
  cd '$T' || exit 1
  source build/envsetup.sh || exit 1
  lunch omni_nx569j-eng || exit 1
  m -j$JOBS recoveryimage
" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
{ echo "=============================================="
echo " 结束: $(date '+%F %T')  rc=$RC"
if [ $RC -eq 0 ]; then
  echo " 产物: $T/out/target/product/nx569j/recovery.img"
  ls -lh "$T/out/target/product/nx569j/recovery.img" 2>/dev/null
fi
echo "=============================================="; } | tee -a "$LOG"
exit $RC
