# LineageOS 16.0 (NX569H) 交互式编译环境变量示例
# 用法: source config/env.example.sh
# 说明: 构建脚本自身已内置这些设置，这里仅用于手动进入 ws 后执行 repo / lunch / m 等命令。

# 仓库根目录（改成你本机的实际路径；也可以不设，默认取本文件所在仓库的上一级）
export NX569_ROOT="${NX569_ROOT:-/mnt/d/nx569h_los16}"

# 干净的 PATH：不要把 Windows 路径（含冒号）带进编译环境，否则内核 Makefile 会报 multiple target patterns
export PATH="$NX569_ROOT/tools/shims:$NX569_ROOT/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# JDK 8（Android 9 不能用系统自带的 JDK 17）
export JAVA_HOME="$NX569_ROOT/tools/jdk8"
export PATH="$JAVA_HOME/bin:$PATH"

# ccache
export USE_CCACHE=1
export CCACHE_DIR="$NX569_ROOT/ws/ccache"
export CCACHE_EXEC=/usr/bin/ccache

# repo 启动器下载源（GitHub 直连不稳时用 ghfast.top 镜像）
export REPO_URL="https://ghfast.top/https://github.com/GerritCodeReview/git-repo"

# 预编译 clang-4691093 / header-abi-dumper 需要 libtinfo.so.5（Ubuntu 24.04 已无此库）
export LD_LIBRARY_PATH="$NX569_ROOT/tools/libtinfo5/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# OTA 打包的临时文件放到工作区（避免写满 C: 盘 / 根分区变只读）
export TMPDIR="$NX569_ROOT/ws/tmp"
mkdir -p "$TMPDIR"
