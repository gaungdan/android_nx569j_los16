#!/bin/bash
# 编译环境快速检查（不解析 lunch，速度比 preflight.sh 快）
# 用法: bash scripts/env_check.sh
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
ok()   { printf '\033[32m[OK]\033[0m   %s\n' "$1"; }
bad()  { printf '\033[31m[FAIL]\033[0m %s\n' "$1"; }

echo "=== 1. 工作区 ==="
if [ -d "$WS" ]; then ok "workspace dir: $WS ($(df -h "$WS" | tail -1 | awk '{print $2" avail"}'))"; else bad "workspace missing -> run scripts/sync_source.sh"; fi

echo "=== 2. Java ==="
J=$ROOT/tools/jdk8/bin/java
[ -x "$J" ] && $J -version 2>&1 | head -1 && ok "JAVA_HOME=$ROOT/tools/jdk8" || bad "JDK8 missing (run scripts/setup_toolchain.sh)"

echo "=== 3. Python2 ==="
P=$ROOT/tools/shims/python
[ -x "$P" ] && $P -V 2>&1 && ok "python shim -> 2.7" || bad "python2 shim broken"
[ "$(readlink -f /usr/bin/python 2>/dev/null)" = "$(readlink -f "$ROOT/tools/shims/python2")" ] && ok "/usr/bin/python -> shim" || bad "/usr/bin/python 未指向 shim"

echo "=== 4. repo ==="
R=$ROOT/tools/bin/repo
export REPO_URL="${REPO_URL:-https://ghfast.top/https://github.com/GerritCodeReview/git-repo}"
[ -x "$R" ] && $R --version 2>&1 | grep -E 'repo launcher' && ok "repo launcher: $R" || bad "repo launcher missing"

echo "=== 5. 工具链 ==="
for c in gcc g++ make bc bison flex gperf zip unzip ccache rsync lzop xsltproc pngcrush git-lfs; do
  command -v $c >/dev/null 2>&1 && ok "$c" || bad "$c missing (sudo apt-get install $c)"
done

echo "=== 6. libtinfo5 ==="
[ -e "$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu/libtinfo.so.5" ] && ok "libtinfo.so.5 present" || bad "libtinfo.so.5 missing"

echo "=== 7. ccache ==="
env -u LD_PRELOAD -u LD_LIBRARY_PATH CCACHE_DIR="$WS/ccache" ccache -s 2>/dev/null | grep -iE 'cache size|cache directory|max size' | head -2 || bad "ccache config missing"

echo "=== 8. git 镜像 ==="
git config --global --get-regexp 'url\..*insteadOf' 2>/dev/null || bad "git insteadOf mirror config missing"

echo "=== 9. locale ==="
locale -a 2>/dev/null | grep -qiE '^en_US\.utf-?8$' && ok "en_US.UTF-8 available" || bad "en_US.UTF-8 missing (sudo locale-gen en_US.UTF-8)"
