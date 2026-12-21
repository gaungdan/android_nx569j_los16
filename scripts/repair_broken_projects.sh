#!/bin/bash
# 清理 repo sync 中断残留的损坏项目骨架（gitdir/对象库/工作树），使其下轮全新重建。
# 用法: bash scripts/repair_broken_projects.sh [repo_sync日志路径]
set -e
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
cd "$WS" || exit 1
export PATH="$ROOT/tools/bin:$PATH"
LOG="${1:-$(ls -t "$ROOT"/logs/repo_sync_*.log 2>/dev/null | head -1)}"
[ -f "$LOG" ] || { echo "[ERR] 找不到 repo sync 日志，请传入日志路径"; exit 1; }
echo "using log: $LOG"

repo list 2>/dev/null > /tmp/repo_list.txt
echo "repo_list entries: $(wc -l < /tmp/repo_list.txt); sample: $(head -1 /tmp/repo_list.txt)"

# 名称级失败(Cannot checkout NAME) -> 映射为路径
grep -aoE 'Cannot checkout [^:]+' "$LOG" | sed 's/Cannot checkout //' | sort -u > /tmp/fail_names.txt || true
# 路径级失败(not a git repository: .../projects/PATH.git)
grep -aoE "not a git repository: '[^']+'" "$LOG" | sed "s|'||g;s|.*projects/||;s|\.git$||" | sort -u > /tmp/fail_paths.txt || true
echo "fail_names=$(wc -l < /tmp/fail_names.txt) fail_paths=$(wc -l < /tmp/fail_paths.txt)"

: > /tmp/repair_paths.txt
while read -r n; do
  [ -z "$n" ] && continue
  p=$(awk -F' : ' -v n="$n" '$2==n{print $1; exit}' /tmp/repo_list.txt)
  [ -n "$p" ] && echo "$p" >> /tmp/repair_paths.txt || echo "NO_PATH_FOR_NAME: $n"
done < /tmp/fail_names.txt
cat /tmp/fail_paths.txt >> /tmp/repair_paths.txt
sort -u /tmp/repair_paths.txt -o /tmp/repair_paths.txt
echo "repair targets: $(wc -l < /tmp/repair_paths.txt)"

while read -r p; do
  [ -z "$p" ] && continue
  n=$(echo "$p" | tr '/' '_')
  printf 'repair %-55s gitdir:%s objdir:%s worktree:%s\n' "$p" \
    "$([ -e .repo/projects/$p.git ] && echo Y || echo -)" \
    "$([ -e .repo/project-objects/$n.git ] && echo Y || echo -)" \
    "$([ -e $p ] && echo Y || echo -)"
  rm -rf ".repo/projects/$p.git" ".repo/project-objects/$n.git" "$p"
done < /tmp/repair_paths.txt
echo REPAIR_DONE
