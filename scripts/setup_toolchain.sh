#!/bin/bash
# 一键准备 LineageOS 16.0 编译工具链（可重复执行，幂等）：
#   - apt 依赖（可加 SKIP_APT=1 跳过）
#   - en_US.UTF-8 locale（soong 需要；TWRP 编译必需）
#   - Python 2.7.17 独立运行时（从仓库自带 bionic deb 解包到 tools/py2root）
#   - libtinfo.so.5 / libncurses.so.5（仓库自带，预编译 clang 需要）
#   - JDK 8 (Temurin 8u514-b01)（自动下载解压到 tools/jdk8）
#   - /usr/bin/python -> python2 shim（预编译 gcc 包装脚本的 shebang 写死 /usr/bin/python）
#   - git 镜像配置（GitHub 走 gh-proxy，AOSP 走 TUNA）
#   - repo 启动器（仓库自带 tools/bin/repo）
#   - ccache 50G
#
# 用法: bash scripts/setup_toolchain.sh
# 可选环境变量:
#   NX569_ROOT            仓库根目录（默认脚本上一级目录）
#   SKIP_APT=1            跳过 apt 安装
#   NX569_GH_PROXY        GitHub 加速前缀，默认 https://gh-proxy.com/
#   NX569_AOSP_MIRROR     AOSP 镜像，默认 https://aosp.tuna.tsinghua.edu.cn/
set -e
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
export NX569_ROOT="$ROOT"
GH_PROXY="${NX569_GH_PROXY:-https://gh-proxy.com/}"
AOSP_MIRROR="${NX569_AOSP_MIRROR:-https://aosp.tuna.tsinghua.edu.cn/}"
JDK_VER="8u514b01"
JDK_TGZ="OpenJDK8U-jdk_x64_linux_hotspot_${JDK_VER}.tar.gz"
JDK_URLS=(
  "https://mirrors.tuna.tsinghua.edu.cn/Adoptium/8/jdk/x64/linux/${JDK_TGZ}"
  "https://github.com/adoptium/temurin8-binaries/releases/download/jdk8u514-b01/${JDK_TGZ}"
  "${GH_PROXY}https://github.com/adoptium/temurin8-binaries/releases/download/jdk8u514-b01/${JDK_TGZ}"
)
# 防止外部注入的 LD_PRELOAD / 旧 libstdc++ 影响 dpkg-deb、tar 等工具
RUN() { env -u LD_PRELOAD -u LD_LIBRARY_PATH "$@"; }

mkdir -p "$ROOT"/{ws/ccache,ws/tmp,logs,backup/out,tools/py2root,tools/libtinfo5,tools/jdk8}

echo "=== [1/7] 系统依赖 ==="
if [ "${SKIP_APT:-0}" = "1" ]; then
  echo "SKIP_APT=1，跳过 apt"
else
  bash "$ROOT/scripts/install_deps.sh"
fi

echo "=== [2/7] locale en_US.UTF-8 ==="
if locale -a 2>/dev/null | grep -qiE '^en_US\.utf-?8$'; then
  echo "已存在 en_US.UTF-8"
else
  sudo locale-gen en_US.UTF-8 || { echo "[WARN] locale-gen 失败，可手动执行: sudo apt-get install -y locales && sudo locale-gen en_US.UTF-8"; }
fi

echo "=== [3/7] libtinfo5 / libncurses5 ==="
LIBDIR="$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu"
if [ -e "$LIBDIR/libtinfo.so.5" ] && [ -e "$LIBDIR/libncurses.so.5" ]; then
  echo "已就绪: $LIBDIR"
else
  mkdir -p "$LIBDIR"
  for deb in "$ROOT"/tools/debs/libtinfo5_*.deb; do
    [ -f "$deb" ] || continue
    RUN dpkg-deb -x "$deb" "$ROOT/tools/libtinfo5"
  done
  # libncurses.so.5 来自 focal 的 libncurses5 包（仓库已自带 .so 副本；缺失时尝试下载）
  if [ ! -e "$LIBDIR/libncurses.so.5" ]; then
    DEB="$ROOT/transfer/libncurses5_6.2-0ubuntu2_amd64.deb"
    mkdir -p "$ROOT/transfer"
    for u in \
      "https://mirrors.tuna.tsinghua.edu.cn/ubuntu/pool/universe/n/ncurses/libncurses5_6.2-0ubuntu2_amd64.deb" \
      "http://archive.ubuntu.com/ubuntu/pool/universe/n/ncurses/libncurses5_6.2-0ubuntu2_amd64.deb"; do
      RUN curl -fsL --retry 2 -m 120 -o "$DEB" "$u" && break || true
    done
    [ -s "$DEB" ] && RUN dpkg-deb -x "$DEB" "$ROOT/tools/libtinfo5" || echo "[WARN] libncurses.so.5 缺失，仅影响部分 host 工具"
  fi
  ls "$LIBDIR" | head -5
fi

echo "=== [4/7] Python 2.7 运行时 ==="
if [ -x "$ROOT/tools/py2root/usr/bin/python2.7" ]; then
  echo "已存在: $ROOT/tools/py2root"
else
  for deb in "$ROOT"/tools/debs/*python2.7*.deb "$ROOT"/tools/debs/libpython2.7*.deb "$ROOT"/tools/debs/libssl1.1_*.deb "$ROOT"/tools/debs/libffi6_*.deb; do
    [ -f "$deb" ] || continue
    echo "  extract $(basename "$deb")"
    RUN dpkg-deb -x "$deb" "$ROOT/tools/py2root"
  done
fi
chmod +x "$ROOT"/tools/shims/python "$ROOT"/tools/shims/python2 "$ROOT"/tools/shims/python2.7 2>/dev/null || true
echo -n "  python shim: "; "$ROOT/tools/shims/python2" -V 2>&1 || { echo "Python2 运行时不可用"; exit 1; }

# 预编译交叉 gcc 是 `#!/usr/bin/python` 包装脚本，Ubuntu 24.04 没有 /usr/bin/python
if /usr/bin/python -V 2>&1 | grep -q 'Python 2\.7'; then
  echo "  /usr/bin/python 已是 Python 2.7"
else
  echo "  创建软链 /usr/bin/python -> $ROOT/tools/shims/python2"
  sudo ln -sf "$ROOT/tools/shims/python2" /usr/bin/python
fi

echo "=== [5/7] JDK 8 ==="
if "$ROOT/tools/jdk8/bin/java" -version 2>&1 | grep -q '1\.8\.0'; then
  echo "已存在: $("$ROOT/tools/jdk8/bin/java" -version 2>&1 | head -1)"
else
  TAR="$ROOT/transfer/$JDK_TGZ"
  mkdir -p "$ROOT/transfer"
  if [ ! -s "$TAR" ]; then
    ok=0
    for u in "${JDK_URLS[@]}"; do
      echo "  下载 $u"
      if RUN curl -fL --retry 3 -m 600 -o "$TAR.part" "$u"; then mv "$TAR.part" "$TAR"; ok=1; break; fi
    done
    [ "$ok" = 1 ] || { echo "[ERR] JDK8 下载失败，请手动下载 $JDK_TGZ 放到 $ROOT/transfer/ 后重跑"; exit 1; }
  fi
  rm -rf "$ROOT/tools/jdk8"; mkdir -p "$ROOT/tools/jdk8"
  RUN tar -xzf "$TAR" -C "$ROOT/tools/jdk8" --strip-components=1
  "$ROOT/tools/jdk8/bin/java" -version 2>&1 | head -1
fi

echo "=== [6/7] repo 启动器 ==="
chmod +x "$ROOT/tools/bin/repo"
export REPO_URL="${REPO_URL:-https://ghfast.top/https://github.com/GerritCodeReview/git-repo}"
"$ROOT/tools/bin/repo" --version 2>&1 | head -1 || true

echo "=== [7/7] git 镜像配置 ==="
RUN git config --global url."${GH_PROXY}https://github.com/".insteadOf "https://github.com/" || true
RUN git config --global url."${AOSP_MIRROR}".insteadOf "https://android.googlesource.com/" || true
RUN git config --global http.sslCAInfo /etc/ssl/certs/ca-certificates.crt || true
RUN git config --global http.postBuffer 524288000 || true
RUN git config --global core.compression 0 || true
echo "  github insteadOf -> ${GH_PROXY}https://github.com/"
echo "  aosp   insteadOf -> ${AOSP_MIRROR}"

echo
echo "✅ 工具链准备完成。下一步:"
echo "   bash $ROOT/scripts/sync_source.sh          # 同步 LineageOS 16.0 + 设备树源码 (约 140G，耗时较长)"
echo "   bash $ROOT/scripts/apply_source_fixes.sh   # 应用内核/WebView/TWRP 目录修复"
echo "   bash $ROOT/scripts/preflight.sh            # 编译前自检"
echo "   bash $ROOT/scripts/start_build.sh 4        # 后台启动编译 (4 线程)"
