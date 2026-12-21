#!/bin/bash
# 同步 LineageOS 16.0 源码 + NX569J/NX569H 设备树/内核/vendor。
# 用法: bash scripts/sync_source.sh [线程数,默认4]
#
# 注意:
#   1) 源码必须放在 ext4 文件系统上（如 WSL 的 ext4.vhdx 或 ~/ 下），
#      不要直接放在 /mnt/d（Windows NTFS 9p 挂载，大小写不敏感且极慢，Android 编译会失败）。
#   2) 必须在 $NX569_ROOT/ws 目录里执行 repo，绝不能在子目录执行 repo init，
#      否则 repo 会向上找到已有 .repo 并改写它。
set -o pipefail
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
JOBS=${1:-4}
export NX569_ROOT="$ROOT"
mkdir -p "$WS" "$ROOT/logs"
LOG="$ROOT/logs/repo_sync_$(date +%Y%m%d_%H%M%S).log"

export PATH="$ROOT/tools/bin:$ROOT/tools/shims:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export JAVA_HOME="$ROOT/tools/jdk8"
export PATH="$JAVA_HOME/bin:$PATH"
export REPO_URL="${REPO_URL:-https://ghfast.top/https://github.com/GerritCodeReview/git-repo}"

cd "$WS" || exit 1

echo "=============================================="
echo " 源码同步目录: $WS"
echo " 日志: $LOG"
echo " 开始: $(date '+%F %T')"
echo "=============================================="

{
  mkdir -p .repo/local_manifests
  cp -f "$ROOT/config/local_manifests/nx569h.xml" .repo/local_manifests/nx569h.xml

  echo "[1/2] repo init (LineageOS 16.0) ..."
  repo init -u https://github.com/LineageOS/android.git -b lineage-16.0 || exit 1

  echo "[2/2] repo sync -j$JOBS (约 709 个项目 / 140G，可断点续传) ..."
  repo sync -c -j"$JOBS" --force-sync --no-clone-bundle --no-tags
  RC=$?
  echo "repo sync rc=$RC"
  echo "结束: $(date '+%F %T')"
  exit $RC
} 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}

if [ $RC -ne 0 ]; then
  echo "[HINT] 同步失败时可查看日志，或运行 scripts/repair_broken_projects.sh 修复中断残留后重跑本脚本"
  exit $RC
fi

echo
echo "✅ 源码同步完成。下一步: bash $ROOT/scripts/apply_source_fixes.sh"
