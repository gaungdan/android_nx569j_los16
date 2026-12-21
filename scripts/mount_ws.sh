#!/bin/bash
# [可选] WSL2 专用：把单独存放在 Windows 盘上的 ext4 vhdx 挂载为工作区 $NX569_ROOT/ws。
# 如果 $NX569_ROOT/ws 本身就是 WSL 内的普通 ext4 目录（推荐、最简单），不需要执行本脚本。
#
# 背景: WSL 重启 / Windows 重启后 wsl --mount 的裸盘会丢失，fstab 里配了 nofail 不会自动挂，
#       需要重新执行本脚本。注意 vhdx 文件放在 D: 盘，不要放 C:（C: 满会导致根分区只读）。
#
# 用法: bash scripts/mount_ws.sh
# 环境变量: NX569_VHDX   vhdx 的 Windows 路径，默认 D:\nx569h_los16\android_build.vhdx
#           NX569_VHDX_UUID  vhdx 内 ext4 分区的 UUID，默认当前工程使用的 UUID
set -e
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
VHDX="${NX569_VHDX:-D:\\nx569h_los16\\android_build.vhdx}"
UUID="${NX569_VHDX_UUID:-fd2ca0ae-c344-462a-a5df-48f8166a2f81}"
WSL=/mnt/c/Windows/System32/wsl.exe

if mountpoint -q "$WS"; then
  echo "[OK] 工作区已挂载: $WS"
  df -h "$WS" | tail -1
  exit 0
fi

if [ ! -x "$WSL" ]; then
  echo "[INFO] 当前不是 WSL 环境（或无 wsl.exe）。若 $WS 是普通目录，直接使用即可，无需挂载。"
  mkdir -p "$WS"
  exit 0
fi

if [ ! -e "/mnt/d/nx569h_los16/android_build.vhdx" ] && [ ! -e "/mnt/c/Windows/System32/wsl.exe" ]; then
  echo "[INFO] 未检测到 vhdx 环境，使用普通目录 $WS"
  mkdir -p "$WS"
  exit 0
fi

echo "[1/2] bare-attach vhdx into WSL2 VM: $VHDX"
"$WSL" --mount "$VHDX" --vhd --bare || true
sleep 2

echo "[2/2] mount UUID=$UUID -> $WS"
mkdir -p "$WS"
sudo mount "UUID=$UUID" "$WS"
df -h "$WS" | tail -1
echo "[DONE] $WS ready"
