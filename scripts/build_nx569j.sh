#!/bin/bash
# NX569H (lineage_nx569j) 编译脚本 — LineageOS 16.0 / Android 9
# 要点1: 干净 PATH —— 避免 Windows 路径(含冒号)污染导致内核 Makefile 报 multiple target patterns
# 要点2: nice 19 + ionice idle + 默认 4 线程 —— 16G 内存下安全，编译时不影响日常办公
# 要点3: LD_LIBRARY_PATH 指向 libtinfo.so.5，TMPDIR 指向工作区（避免 /tmp 写满根分区）
# 用法: bash scripts/build_nx569j.sh [线程数,默认4]
set -o pipefail
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
JOBS=${1:-4}
LOG="$ROOT/logs/build_$(date +%Y%m%d_%H%M%S).log"
export NX569_ROOT="$ROOT"

[ -d "$WS" ] || { echo "[ERR] 工作区不存在: $WS，请先运行 scripts/sync_source.sh"; exit 1; }
mkdir -p "$ROOT/logs"
cd "$WS" || exit 1

# ---- 清理污染环境变量，重建干净 PATH ----
unset LD_PRELOAD LD_LIBRARY_PATH
export PATH="$ROOT/tools/shims:$ROOT/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export JAVA_HOME="$ROOT/tools/jdk8"
export PATH="$JAVA_HOME/bin:$PATH"
export USE_CCACHE=1
export CCACHE_DIR="$WS/ccache"
export CCACHE_EXEC=/usr/bin/ccache
export LC_ALL=C
# 预编译 clang 4.9/clang++ 依赖 libtinfo.so.5 / libncurses.so.5（Ubuntu 24.04 已移除，使用从 focal/bionic 提取的副本）
export LD_LIBRARY_PATH="$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
# 临时文件放到工作区 ext4，避免占用 WSL 根分区（C: 满时根分区会 remount 为只读，OTA 签名失败）
export TMPDIR="$WS/tmp"
mkdir -p "$TMPDIR"

main() {
  echo "=============================================="
  echo " 日志文件: $LOG"
  echo " java    : $(java -version 2>&1 | head -1)"
  echo " python  : $(python -V 2>&1)  (/usr/bin/python -> $(readlink -f /usr/bin/python))"
  echo " 并发    : $JOBS 线程 (nice 19 / ionice idle)"
  echo " 开始    : $(date '+%F %T')"
  echo "=============================================="

  # 在低优先级子 shell 里执行（m 是 envsetup 的函数，无法被 nice/ionice 直接 exec）
  nice -n 19 ionice -c 3 bash -c "
    cd '$WS' || exit 1
    source build/envsetup.sh || exit 1
    lunch lineage_nx569j-userdebug || exit 1
    m -j$JOBS bacon
  "
  RC=$?
  echo "=============================================="
  echo " 结束: $(date '+%F %T')  rc=$RC"
  if [ $RC -eq 0 ]; then
    echo " 产物目录: $WS/out/target/product/nx569j/"
    ls -lh "$WS/out/target/product/nx569j/"*.zip "$WS/out/target/product/nx569j/"*.img 2>/dev/null | tail -6
  fi
  echo "=============================================="
  return $RC
}

main 2>&1 | tee -a "$LOG"
exit ${PIPESTATUS[0]}
