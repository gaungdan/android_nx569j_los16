#!/bin/bash
# 安装 LineageOS 16.0 (Android 9) 编译所需的 Ubuntu 软件包，并配置 ccache。
# 适用于 Ubuntu 24.04（也兼容 20.04/22.04）。可重复执行。
# 用法: bash scripts/install_deps.sh
set -e
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

echo "[1/3] apt-get update ..."
sudo apt-get update

# 注意: 列表里个别包在 Ubuntu 24.04 已改名/移除（如 libwxgtk3.0-dev -> libwxgtk3.2-dev），
# 这里自动过滤掉当前源里不存在的包，只装存在的。
LIST="bc bison build-essential ccache curl flex g++-multilib gcc-multilib git gnupg gperf \
imagemagick lib32ncurses-dev lib32readline-dev lib32z1-dev liblz4-tool libncurses-dev \
libsdl1.2-dev libssl-dev libwxgtk3.2-dev libxml2 libxml2-utils lzop pngcrush rsync \
schedtool squashfs-tools xsltproc zip zlib1g-dev unzip git-lfs tmux locales brotli"
KEEP=""; MISS=""
for p in $LIST; do
  if apt-cache show "$p" >/dev/null 2>&1; then KEEP="$KEEP $p"; else MISS="$MISS $p"; fi
done
echo "[info] 当前 apt 源中不存在的包（已跳过）: ${MISS:-无}"

echo "[2/3] 安装编译依赖 ..."
# 如果 C: 盘紧张，可用 -o Dir::Cache::archives=... 把 apt 缓存重定向到 D 盘
sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y $KEEP

echo "[3/3] ccache 配置 (50G) ..."
mkdir -p "$ROOT/ws/ccache"
CCACHE_DIR="$ROOT/ws/ccache" ccache -M 50G >/dev/null
CCACHE_DIR="$ROOT/ws/ccache" ccache -s 2>/dev/null | head -3 || true

echo "[DONE] 依赖安装完成"
