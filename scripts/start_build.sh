#!/bin/bash
# 一键启动 LineageOS 16.0 编译（tmux 会话，关掉终端也不会中断）
# 用法: bash scripts/start_build.sh [线程数,默认4]
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
JOBS=${1:-4}
SESSION=los16
export NX569_ROOT="$ROOT"

command -v tmux >/dev/null 2>&1 || { echo "[ERR] 缺少 tmux，请先 sudo apt-get install -y tmux"; exit 1; }

bash "$ROOT/scripts/preflight.sh" || { echo "自检未通过，已中止"; exit 1; }

if tmux has-session -t $SESSION 2>/dev/null; then
  echo "已有编译会话在运行"; echo "查看: tmux attach -t $SESSION"; exit 0
fi

tmux new-session -d -s $SESSION "bash $ROOT/scripts/build_nx569j.sh $JOBS; echo; echo '=== 编译已结束，可关闭此窗口 (Ctrl-b 然后 d 脱离) ==='; read"
echo "✅ 已在后台启动编译 (tmux 会话: $SESSION, 线程: $JOBS)"
echo ""
echo " 查看实时进度: tmux attach -t $SESSION     (脱离: 先按 Ctrl-b 再按 d)"
echo " 只看日志尾部: tail -f \$(ls -t $ROOT/logs/build_*.log | head -1)"
echo " 查 ccache 命中: CCACHE_DIR=$ROOT/ws/ccache ccache -s"
