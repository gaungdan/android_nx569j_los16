#!/bin/bash
# 编译前自检 — 全部通过才开始编译
# 用法: bash scripts/preflight.sh
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
export NX569_ROOT="$ROOT"
PASS=0; FAIL=0
ok(){ printf '\033[32m[ OK ]\033[0m %s\n' "$1"; PASS=$((PASS+1)); }
no(){ printf '\033[31m[FAIL]\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }

echo "=========== NX569H (LineageOS 16.0) 编译环境自检 ==========="

# 1 工作区
if [ -d "$WS" ]; then
  FS=$(df -T "$WS" 2>/dev/null | tail -1 | awk '{print $2}')
  if [ "$FS" = "9p" ] || [ "$FS" = "drvfs" ]; then
    no "工作区在 $FS 文件系统上 ($WS)，Android 编译要求 ext4（会大小写不敏感/极慢）"
  else
    ok "工作区就绪 ($FS, 已用/总量: $(df -h "$WS" | tail -1 | awk '{print $3" / "$2}'))"
  fi
else no "工作区不存在: $WS → 运行 scripts/sync_source.sh"; fi

# 2 磁盘余量 (>60G)
FREE=$(df -m "$WS" 2>/dev/null | tail -1 | awk '{print $4}')
[ -n "$FREE" ] && [ "$FREE" -gt 61440 ] && ok "剩余空间 $((FREE/1024))G > 60G" || no "剩余空间不足 ($(( ${FREE:-0}/1024 ))G)"

# 3 /usr/bin/python -> python2
if [ "$(readlink -f /usr/bin/python 2>/dev/null)" != "" ] && /usr/bin/python -V 2>&1 | grep -q 'Python 2\.7'; then
  ok "/usr/bin/python = Python 2.7 (prebuilt gcc 包装器依赖)"
else no "/usr/bin/python 不是 Python2 → sudo ln -sf $ROOT/tools/shims/python2 /usr/bin/python"; fi

# 4 JDK8
if "$ROOT/tools/jdk8/bin/java" -version 2>&1 | grep -q '1\.8\.0'; then ok "JDK8 $("$ROOT/tools/jdk8/bin/java" -version 2>&1 | head -1 | cut -d'"' -f2)"; else no "JDK8 异常 (运行 scripts/setup_toolchain.sh)"; fi

# 5 libtinfo5（预编译 clang 需要）
if [ -e "$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu/libtinfo.so.5" ]; then ok "libtinfo.so.5 存在"; else no "缺少 tools/libtinfo5/lib/x86_64-linux-gnu/libtinfo.so.5"; fi

# 6 交叉工具链包装器
TC=$WS/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin/aarch64-linux-android-gcc
if [ -x "$TC" ] && "$TC" --version 2>/dev/null | grep -q '4\.9'; then ok "交叉 gcc 4.9 可执行"; else no "交叉 gcc 4.9 无法执行（检查 /usr/bin/python 软链）"; fi

# 7 内核 defconfig
K=$WS/kernel/nubia/msm8976
[ -f "$K/arch/arm64/configs/lineageos_nx569j_defconfig" ] && ok "内核 defconfig 存在" || no "内核 defconfig 缺失"

# 8 设备树 / vendor
[ -f "$WS/device/nubia/nx569j/lineage_nx569j.mk" ] && ok "设备树 lineage_nx569j.mk" || no "设备树缺失"
[ -f "$WS/vendor/nubia/nx569j/nx569j-vendor.mk" ] && ok "vendor blobs ($(du -sh "$WS/vendor/nubia/nx569j" 2>/dev/null | cut -f1))" || no "vendor 缺失"

# 9 内核 dtc 修复
DTC="$K/scripts/dtc/dtc-lexer.lex.c_shipped"
if [ -f "$DTC" ] && ! grep -q '^YYLTYPE yylloc;' "$DTC"; then ok "内核 dtc yylloc 已修复"; else no "内核 dtc 未修复 → 运行 scripts/apply_source_fixes.sh"; fi

# 10 webview LFS
WV_OK=1
for arch in arm64 arm x86_64 x86; do
  S=$(stat -c%s "$WS/external/chromium-webview/prebuilt/$arch/webview.apk" 2>/dev/null || echo 0)
  [ "$S" -gt 1000000 ] || WV_OK=0
done
[ "$WV_OK" = 1 ] && ok "chromium-webview APK 已拉取 (非 LFS 指针)" || no "webview.apk 仍为 LFS 指针 → 运行 scripts/apply_source_fixes.sh"

# 11 TWRP 目录忽略标记（存在 ws/twrp 时）
if [ -d "$WS/twrp" ] && [ ! -f "$WS/twrp/.find-ignore" ]; then
  no "ws/twrp 存在但缺少 .find-ignore → 运行 scripts/apply_source_fixes.sh"
else
  ok "ws/twrp 忽略标记正常"
fi

# 12 依赖命令
MISS=""
for c in gcc g++ make bc bison flex gperf zip unzip ccache rsync lzop xsltproc pngcrush python2 git-lfs; do
  command -v $c >/dev/null 2>&1 || MISS="$MISS $c"
done
[ -z "$MISS" ] && ok "编译依赖命令齐全" || no "缺命令:$MISS"

# 13 ccache
SZ=$(env -u LD_PRELOAD -u LD_LIBRARY_PATH CCACHE_DIR="$WS/ccache" ccache -s 2>/dev/null | grep -iE 'cache size|cache directory' | head -1 | sed 's/^[^:]*: *//')
[ -n "$SZ" ] && ok "ccache: $SZ" || no "ccache 未配置 (CCACHE_DIR=$WS/ccache)"

# 14 lunch 可解析
OUT=$(cd "$WS" && export PATH="$ROOT/tools/shims:$ROOT/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" JAVA_HOME="$ROOT/tools/jdk8" && export PATH="$JAVA_HOME/bin:$PATH" LD_LIBRARY_PATH="$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu" TMPDIR="$WS/tmp" && mkdir -p "$TMPDIR" && source build/envsetup.sh >/dev/null 2>&1 && lunch lineage_nx569j-userdebug 2>/dev/null | grep -c 'TARGET_PRODUCT')
[ "${OUT:-0}" -ge 1 ] && ok "lunch lineage_nx569j-userdebug 解析通过" || no "lunch 解析失败"

echo "=========================================="
echo " 通过 $PASS 项, 失败 $FAIL 项"
[ $FAIL -eq 0 ] && echo " ✅ 环境就绪，可以开始编译" || echo " ❌ 请先修复失败项"
exit $FAIL
