#!/bin/bash
# 一键启动 TWRP 编译（tmux 会话，关终端不中断）
# 用法: bash scripts/twrp/start_twrp.sh [线程数,默认4]
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
JOBS=${1:-4}
SESSION=los16-twrp
export NX569_ROOT="$ROOT"

[ -d "$ROOT/ws/twrp/.repo" ] || { echo "[ERR] TWRP 树未就绪（参考 docs/TWRP.md）"; exit 1; }

if tmux has-session -t $SESSION 2>/dev/null; then
  echo "已有 TWRP 编译会话"; echo "查看: tmux attach -t $SESSION"; exit 0
fi

tmux new-session -d -s $SESSION "bash $ROOT/scripts/twrp/build_twrp.sh $JOBS; echo; echo '=== TWRP 编译结束 ==='; read"
echo "✅ 已启动 TWRP 编译 (tmux: $SESSION, 线程: $JOBS)"
echo " 查看: tmux attach -t $SESSION    (脱离: Ctrl-b 再按 d)"
echo " 日志: tail -f \$(ls -t $ROOT/logs/twrp_build_*.log | head -1)"
echo " 产物: $ROOT/ws/twrp/out/target/product/nx569j/recovery.img"
