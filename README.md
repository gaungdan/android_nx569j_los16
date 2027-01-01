# android_nx569j_los16

Nubia Z17 mini（NX569H / NX569J，高通 msm8976）**LineageOS 16.0（Android 9）自编译工程**。

本仓库整理了从零开始编译这台机器 LOS16 ROM 所需的**全部脚本、配置、工具链补丁、源码修复和踩坑记录**，
目标是在**另一台电脑上按步骤重跑即可编出同样的 ROM**。

- 已验证产物（2026-12-21 编译成功）：
  - `lineage-16.0-20261221-UNOFFICIAL-nx569j.zip`（649,441,454 字节）
  - SHA256: `9755523469e6010a3ed1fb944ed5091fca169eaf56e06ae4831ee9d4eb9bc829`
  - MD5: `b0322b18b59792b3e66ed52970703130`
  - Release 下载页：https://github.com/gaungdan/android_nx569j_los16/releases/tag/lineage-16.0-20261221
- 编译配置：`lunch lineage_nx569j-userdebug` → `m -j4 bacon`，设备断言 `NX569J,NX569H`（NX569H 原生支持）
- TWRP recovery 自编译见另一仓库：[android_device_nubia_nx569j_twrp](https://github.com/gaungdan/android_device_nubia_nx569j_twrp)，本仓库内摘要在 [docs/TWRP.md](docs/TWRP.md)

> 说明：仓库里的脚本/配置整理自实际成功构建的环境，逻辑与原构建一致；但尚未在一台全新机器上端到端重跑过，
> 如遇问题请对照文末「踩坑记录」排查，欢迎提 Issue。

---

## 1. 环境要求

| 项目 | 要求 |
|------|------|
| 系统 | Windows 11 + WSL2 Ubuntu 24.04（推荐），或原生 Ubuntu 20.04 / 22.04 / 24.04 |
| 内存 | 16GB 及以上（编译用 `-j4`，16GB 内存 + 16GB swap 实测稳定） |
| 磁盘 | **200GB+ 可用空间**（源码约 141GB + out 约 40GB + ccache 上限 50GB） |
| 文件系统 | 源码**必须**放在 ext4 上（WSL 的 ext4.vhdx 或 WSL 根文件系统 `~/`），**不要**直接放 `/mnt/d`（NTFS/9p，大小写不敏感且极慢） |
| 网络 | 需要访问 GitHub 与 AOSP（国内需镜像，脚本已配置 gh-proxy + TUNA 清华源） |

> WSL2 建议配置（`config/wslconfig.suggested`，复制到 `C:\Users\<你>\.wslconfig`）：
> `memory=16GB`、`swap=16GB`、`swapFile=D:\nx569h_los16\swap.vhdx`（**放 D 盘，别放 C 盘**）、`networkingMode=mirrored`。
>
> **C 盘空间警告**：WSL 发行版自身的 `ext4.vhdx` 默认在 C 盘，C 盘写满会导致 WSL 根分区被 ext4 重挂为只读
> （本工程 OTA 打包时就因此失败过）。请保证 C 盘至少留 10GB+，把源码树/swap/ccache/临时文件都放到 D 盘或独立的 ext4 vhdx。

---

## 2. 仓库内容

```
android_nx569j_los16/
├── README.md                     # 本文件（快速开始 + 踩坑记录）
├── docs/TWRP.md                  # TWRP 自编译说明与坑点
├── config/
│   ├── local_manifests/nx569h.xml    # 设备树/内核/vendor 三个仓库的本地 manifest
│   ├── twrp_patch/                   # TWRP 产品配置（omni_nx569j.mk 等）
│   ├── wslconfig.suggested           # WSL2 配置建议
│   └── env.example.sh                # 交互式编译环境变量示例
├── patches/
│   └── kernel-dtc-yylloc.patch       # 内核 dtc GCC13 修复补丁（供参考，脚本自动应用）
├── scripts/
│   ├── setup_toolchain.sh            # 一键准备工具链（apt 依赖、JDK8、Python2、libtinfo5、镜像配置...）
│   ├── install_deps.sh               # 只装 apt 依赖 + ccache
│   ├── sync_source.sh                # repo init + repo sync（LOS16 + nx569j 设备树）
│   ├── apply_source_fixes.sh         # 内核 dtc / TWRP .find-ignore / webview LFS / privapp 白名单修复（幂等）
│   ├── preflight.sh                  # 编译前自检（14 项）
│   ├── build_nx569j.sh               # 编译主脚本（干净环境 + nice/ionice + 日志）
│   ├── start_build.sh                # 自检 + tmux 后台启动编译
│   ├── collect_outputs.sh            # 收集 zip/img 到 backup/out 并生成 md5/sha256
│   ├── fix_ota_zip.py                # 把 lineage-*.zip 修成 TWRP 可直刷的 -twrp.zip（去断言 + 分区路径）
│   ├── mount_ws.sh                   # [可选] WSL2 重新挂载 ext4 vhdx 工作区
│   ├── env_check.sh                  # 快速环境检查
│   ├── repair_broken_projects.sh     # 修复 repo sync 中断残留的损坏项目
│   └── twrp/                         # TWRP 编译脚本（apply_twrp_patch/build_twrp/start_twrp 等）
└── tools/
    ├── bin/repo                      # repo 启动器 v2.74
    ├── shims/python2                 # Python 2.7 独立运行时包装脚本（python/python2.7 为软链）
    ├── libtinfo5/                    # libtinfo.so.5 + libncurses.so.5（Ubuntu 24.04 已移除）
    └── debs/                         # bionic 的 python2.7 debs + libtinfo5 deb（供解包）
```

源码本身（LineageOS + 设备树，约 141GB）不入库，由 `scripts/sync_source.sh` 通过 repo 拉取。

---

## 3. 快速开始（推荐流程）

假设仓库克隆到 ext4 路径，例如 `~/android_nx569j_los16`（下面用 `$ROOT` 表示仓库根目录）：

```bash
# 0) 获取本仓库（任选其一）
git clone https://github.com/gaungdan/android_nx569j_los16.git ~/android_nx569j_los16
cd ~/android_nx569j_los16
export NX569_ROOT="$PWD"          # 可选：不设时脚本自动取仓库根目录

# 1) 准备工具链（会 sudo 安装 apt 包、生成 locale、下载 JDK8、建 /usr/bin/python 软链、配置 git 镜像、ccache）
bash scripts/setup_toolchain.sh

# 2) 同步源码（约 709 个项目 / 141GB，耗时数小时，可中断后重跑）
bash scripts/sync_source.sh 4

# 3) 应用源码修复（内核 dtc、webview Git LFS、TWRP 目录 .find-ignore、设备树 privapp 白名单）
bash scripts/apply_source_fixes.sh

# 4) 编译前自检（必须全部 [ OK ]）
bash scripts/preflight.sh

# 5) 后台启动编译（tmux，4 线程，nice 19 + ionice idle）
bash scripts/start_build.sh 4

# 6) 查看进度
tmux attach -t los16        # 脱离: Ctrl-b 然后 d
tail -f logs/build_*.log
CCACHE_DIR=$PWD/ws/ccache ccache -s

# 7) 编译成功后收集产物 + 校验
bash scripts/collect_outputs.sh

# 8) 生成 TWRP 可直接刷入的包（原版 zip 的断言/分区路径在 TWRP 下会失败，见 5.5）
python3 scripts/fix_ota_zip.py backup/out/lineage-16.0-<日期>-UNOFFICIAL-nx569j.zip
```

产物位置：`ws/out/target/product/nx569j/lineage-16.0-<日期>-UNOFFICIAL-nx569j.zip`，
`collect_outputs.sh` 会复制到 `backup/out/` 并生成 `.md5` / `.sha256`；
`fix_ota_zip.py` 会再生成 `...-twrp.zip`（及 `.md5` / `.sha256`），**TWRP 刷这个**。

### 使用独立 ext4 vhdx 作为工作区（可选，原构建机做法）

如果 WSL 根分区空间不够，可以在 Windows 侧准备一个动态扩展的 ext4.vhdx（例如放在 `D:\nx569h_los16\android_build.vhdx`），
挂载到 `$ROOT/ws`：

```bash
# 一次性：把 vhdx 裸盘挂进 WSL2 并格式化 ext4（略，参考 WSL 文档）
# 日常/WSL 重启后：重新挂载
bash scripts/mount_ws.sh
```

> 注意：WSL 重启后 `wsl --mount --vhd --bare` 的挂载会丢失，即使 `/etc/fstab` 配了 `nofail` 也需要手动重新挂。
> 脚本默认用 UUID `fd2ca0ae-c344-462a-a5df-48f8166a2f81`，可用 `NX569_VHDX_UUID` 覆盖。
> 如果 `$ROOT/ws` 本身就是 WSL ext4 上的普通目录，则**不需要**执行 `mount_ws.sh`。

### 手动编译（不用脚本时）

```bash
source config/env.example.sh
cd "$NX569_ROOT/ws"
source build/envsetup.sh
lunch lineage_nx569j-userdebug
m -j4 bacon
```

---

## 4. 脚本一览

| 脚本 | 作用 |
|------|------|
| `scripts/setup_toolchain.sh` | 幂等准备全部工具链：apt 依赖、locale、Python2.7、libtinfo5、JDK8、repo、git 镜像、ccache。可用 `SKIP_APT=1` 跳过 apt，`NX569_GH_PROXY` / `NX569_AOSP_MIRROR` 覆盖镜像 |
| `scripts/install_deps.sh` | 只安装 apt 编译依赖并配置 ccache 50G |
| `scripts/sync_source.sh [jobs]` | 在 `ws/` 执行 `repo init -u https://github.com/LineageOS/android.git -b lineage-16.0` + 放入本地 manifest + `repo sync` |
| `scripts/apply_source_fixes.sh` | 幂等修复：内核 dtc `yylloc`、`ws/twrp/.find-ignore`、4 个架构 webview.apk 的 `git lfs pull`、设备树 privapp 白名单（补 `org.codeaurora.ims` + 改装到 system） |
| `scripts/preflight.sh` | 14 项自检（工作区/空间/python/JDK8/libtinfo5/交叉 gcc/内核/设备树/vendor/dtc/webview/TWRP 标记/命令/ccache/lunch） |
| `scripts/start_build.sh [jobs]` | 自检通过后在 tmux 会话 `los16` 里启动 `build_nx569j.sh` |
| `scripts/build_nx569j.sh [jobs]` | 编译主脚本：清理 `LD_PRELOAD`/`LD_LIBRARY_PATH`/污染 PATH，设置 JDK8/ccache/TMPDIR/libtinfo5，`nice 19 + ionice idle` 执行 `m bacon`，日志写 `logs/build_*.log` |
| `scripts/collect_outputs.sh` | 收集 `lineage-*.zip`、`boot.img`、`recovery.img`、`system.img` 到 `backup/out/` 并生成校验文件 |
| `scripts/fix_ota_zip.py` | 把 `backup/out/lineage-*.zip` 修成 TWRP 可直刷的 `-twrp.zip`：删设备断言（TWRP 里 `ro.product.device=nx569j` 小写，大写 assert 会 E3004）、`/dev/block/bootdevice/by-name/`→`/dev/block/by-name/`（TWRP 无 bootdevice 目录，否则 E1001），并重算 md5/sha256 |
| `scripts/env_check.sh` | 快速环境检查（不跑 lunch） |
| `scripts/mount_ws.sh` | [可选] WSL2 重新挂载 ext4 vhdx 到 `ws/` |
| `scripts/repair_broken_projects.sh [log]` | 根据 repo sync 日志清理损坏项目骨架后重试同步 |
| `scripts/twrp/*` | TWRP 编译相关（见 [docs/TWRP.md](docs/TWRP.md)） |

---

## 5. 踩坑记录（重点）

以下全部是实际编译过程中踩到并已修复的坑；脚本已自动处理，列出来是为了换机器/换版本时知道根因。

### 5.1 工具链 / 环境类

| # | 现象 | 根因 | 解决 |
|---|------|------|------|
| 1 | `apt` / `dpkg-deb` / 部分工具莫名报 `GLIBCXX_3.4.32 not found`、`XZ_5.4` 等 | 宿主 IDE/沙箱注入 `LD_PRELOAD` 和旧版 `LD_LIBRARY_PATH` | 运行这些命令前 `env -u LD_PRELOAD -u LD_LIBRARY_PATH ...`；构建脚本开头直接 `unset LD_PRELOAD LD_LIBRARY_PATH` |
| 2 | 内核编译报 `Makefile:801: *** multiple target patterns. Stop.` | 环境 `PATH` 里混入 Windows 路径（带 `:` / `;`），被内核 `$(shell ...)` 污染到 `vmlinux-deps` | 构建脚本重建干净的 Linux `PATH`，不继承宿主的 PATH |
| 3 | 内核/prebuilt 工具报 `cannot execute: required file not found`，或 make 变量变成乱码 | Android 9 预编译交叉 gcc 是 `#!/usr/bin/python` 包装脚本，Ubuntu 24.04 没有 `/usr/bin/python`（也没有 python2 包） | 用 bionic 的 python2.7 deb 解包到 `tools/py2root` + `tools/shims/python2`，并 `sudo ln -sf tools/shims/python2 /usr/bin/python` |
| 4 | 系统 Java 17 编 Android 9 报错 | Android 9 只支持 JDK 8 | 使用 Temurin JDK 8（`tools/jdk8`，`JAVA_HOME` 覆盖系统 Java） |
| 5 | `clang-4691093/bin/clang++.real: error while loading shared libraries: libtinfo.so.5` | Ubuntu 24.04 已移除 libtinfo5/libncurses5 | 从 focal/bionic deb 提取 `libtinfo.so.5`、`libncurses.so.5` 到 `tools/libtinfo5`，构建时 `LD_LIBRARY_PATH` 指向它（header-abi-dumper 也需要 `libncurses.so.5`） |
| 6 | soong 报 `System doesn't support either C.UTF-8 or en_US.UTF-8` / `lunch` 说没有 product | Ubuntu 24.04 只有 `C.utf8`，soong 只认 `C.UTF-8`/`en_US.UTF-8` | `sudo apt-get install -y locales && sudo locale-gen en_US.UTF-8`（TWRP 编译必需，LOS 建议配置） |
| 7 | 编完很慢 / 重复编译 | 没开 ccache | `USE_CCACHE=1` + `CCACHE_DIR=ws/ccache` + `ccache -M 50G` |
| 8 | 安装依赖时部分包找不到 | Ubuntu 24.04 包名变化（如 `libwxgtk3.0-dev` → `libwxgtk3.2-dev`；`python2`、`openjdk-8` 无包） | `install_deps.sh` 自动过滤不存在的包；python2/JDK8 用独立方案替代 |

### 5.2 源码 / 编译类

| # | 现象 | 根因 | 解决 |
|---|------|------|------|
| 9 | 内核 `scripts/dtc` 链接失败：`multiple definition of 'yylloc'` | Ubuntu 24.04 的 GCC 13 默认 `-fno-common`，dtc 的 lexer/parser 两份源码都定义了 `YYLTYPE yylloc;` | `kernel/nubia/msm8976/scripts/dtc/dtc-lexer.lex.c_shipped` 第 640 行改为 `extern YYLTYPE yylloc;`（见 `patches/kernel-dtc-yylloc.patch`，`apply_source_fixes.sh` 自动处理） |
| 10 | soong 启动失败：`module "pom2mk" already defined` 等大量重复模块 | TWRP 源码树放在 `ws/twrp` 下，被 LOS16 的 soong 递归扫描到 | 创建空文件 `ws/twrp/.find-ignore`（soong 的 finder 会跳过含该文件的目录），`apply_source_fixes.sh` 自动创建 |
| 11 | OTA 打包最后一步 `signapk.jar failed`：`ZipException: zip END header not found` | `external/chromium-webview/prebuilt/{arm64,arm,x86_64,x86}/webview.apk` 是 134 字节的 Git LFS 指针文件（仓库配置了 `filter.lfs.smudge=git-lfs smudge --skip`，checkout 时不会拉取） | 在 4 个目录分别执行 `git lfs pull`（实测 `review.lineageos.org` 可直连，共下载约 800MB）；`apply_source_fixes.sh` 会检查文件大小并自动拉取 |
| 12 | OTA 打包报 `Read-only file system`（`/tmp/tmpXXXX.zip` 写失败），之后 WSL 重启 | WSL 根分区 `ext4.vhdx` 在 C 盘，打包时 `/tmp` 临时文件（system.new.dat 等数 GB）把 C 盘写满，ext4 被重挂为只读 | 构建脚本设 `TMPDIR=$ROOT/ws/tmp`（放在 D 盘的工作区 ext4 上）；同时保持 C 盘有足够余量，vhdx/swap/apt 缓存都放 D 盘 |
| 13 | WSL/Windows 重启后编译目录空了 / 提示工作区未挂载 | `wsl --mount --vhd --bare` 的裸盘挂载重启后丢失 | 执行 `scripts/mount_ws.sh` 重新裸挂 + 按 UUID 挂载；或直接用 WSL ext4 普通目录作 `ws` |
| 14 | `m` 命令在 `nice`/`ionice` 下无法执行 | `m` 是 `build/envsetup.sh` 定义的 bash 函数，不是可执行文件 | 用 `nice -n 19 ionice -c 3 bash -c "source build/envsetup.sh; lunch ...; m -j4 bacon"` |
| 15 | 编译日志文件 0 字节 | 该环境下 `exec > >(tee -a log)` 进程替换异常 | 改为 `main 2>&1 \| tee -a "$LOG"`，返回码用 `${PIPESTATUS[0]}` |
| 16 | `repo init` 把已有仓库的 `.repo` 改写了 | repo 会向上查找已有 `.repo`；在 `ws/twrp` 子目录执行 `repo init` 会把 `ws/.repo`（LOS16）改成 TWRP 的 manifest | 永远不要在已有 repo 的子目录执行 `repo init`；编 TWRP 时先 `mv ws/.repo ws/.repo.los16tmp` 再在 `ws/twrp` init，完成后移回（详见 docs/TWRP.md） |
| 17 | 编译在 `/mnt/d` 上失败或奇慢 | Windows NTFS 9p 挂载大小写不敏感、不支持 Linux 符号链接语义/权限，Android 构建树需要 ext4 | 源码放 ext4（WSL 根文件系统或独立 ext4 vhdx 挂载到 `ws`），脚本 preflight 会检测并报错 |
| 18 | 内存不足 / 系统卡死 | 16GB 内存跑 `-j8` 以上容易 OOM | 用 `-j4` + `nice 19` + `ionice idle`；宿主 16GB 内存配 16GB swap |

### 5.3 网络 / 镜像类

| # | 现象 | 根因 | 解决 |
|---|------|------|------|
| 19 | `repo sync` 卡在 AOSP 项目 `Failed to connect` | LOS16 manifest 里 598 个 AOSP 项目指向 `android.googlesource.com`，国内不可达 | git 全局 `insteadOf`：`https://aosp.tuna.tsinghua.edu.cn/` 替换 `https://android.googlesource.com/`（`setup_toolchain.sh` 自动配置） |
| 20 | GitHub 克隆/拉取超时或很慢 | GitHub 直连不稳定 | git 全局 `insteadOf`：`https://gh-proxy.com/https://github.com/` 替换 `https://github.com/`；repo 启动器用 `REPO_URL=https://ghfast.top/https://github.com/GerritCodeReview/git-repo` |
| 21 | git 报 SSL 证书错误 | 环境缺少 CA 配置 | `git config --global http.sslCAInfo /etc/ssl/certs/ca-certificates.crt`；`postBuffer=500M`、`core.compression=0` |
| 22 | apt 下载失败 | 官方源在国内不稳定 | 换清华 TUNA 源（`/etc/apt/sources.list.d/ubuntu.sources`），或见 `config` 说明 |
| 23 | webview `git lfs pull` 拉不动 | LFS 端点 `review.lineageos.org` 偶发不可达 | 重试；或从 GitHub 镜像 / Release 手动下载对应架构 `webview.apk` 放到 `external/chromium-webview/prebuilt/<arch>/webview.apk`（4 个架构各一个，arm64/arm/x86_64/x86） |
| 24 | 用 GitHub API / Release 时 `github.com` 连接超时 | 国内到 `github.com` 的 IP 经常丢包（`api.github.com` 相对稳定） | 用 `curl --resolve github.com:443:<可用IP>` 或镜像；上传 Release 走 `api.github.com` + `uploads.github.com` |

### 5.4 磁盘 / 资源类

| # | 说明 |
|---|------|
| 25 | 源码同步后：`ws` 约 141GB（`.repo` 约 67GB + 工作树约 74GB），`out` 约 40GB，ccache 上限 50GB → 工作区建议预留 200GB+ |
| 26 | WSL 的 `ext4.vhdx` 是动态扩展的，删文件不会自动缩回；C 盘紧张时把 swap/apt 缓存/工作区 vhdx 全部放 D 盘 |
| 27 | 不要用 `sudo` 跑编译（会让 `out/` 变成 root 属主，后续普通用户无法写入）；只有 `setup_toolchain.sh` 内部的 apt/locale/软链需要 sudo |
| 28 | 编译中途失败直接重跑 `start_build.sh` 即可，ninja/ccache 会增量续编（实测最终增量续跑 13 分钟完成 OTA 打包） |

### 5.5 真机刷入 / 首次开机类（NX569H + TWRP 3.7.0_9 实测，2027-01-01）

编译成功不等于能开机；以下 4 条是真机实测（刷入 → 首次启动 → 联网）踩到并已修复的坑。

| # | 现象 | 根因 | 解决 |
|---|------|------|------|
| 29 | TWRP 刷入 OTA zip 直接报 `E3004: This package is for device: NX569J,NX569H; this device is nx569j` | releasetools 生成的 assert 写死大写 `NX569J/NX569H`；而 TWRP 的 `default.prop` 里 `ro.product.device/ro.build.product=nx569j`（device tree 名，小写） | 用 `scripts/fix_ota_zip.py` 删掉 updater-script 的设备断言后重打包（TWRP 默认不校验 zip 签名，无需重新 signapk） |
| 30 | 断言过了之后刷到一半报 `E1001: Failed to update system image`（`boot.img` 也写不进） | updater-script 的块设备路径是 `/dev/block/bootdevice/by-name/...`（fstab 写法）；TWRP 3.7.0_9（android-9 底座）不创建 `bootdevice` 符号链接，只有 `/dev/block/by-name/...` | 同上脚本把路径替换为 `/dev/block/by-name/`；或者把设备树 `rootdir/fstab.qcom` 统一改成 `by-name` 路径后重编 |
| 31 | 首次开机卡在 LineageOS 开机动画无限循环（`logcat`: `FATAL EXCEPTION IN SYSTEM PROCESS: java.lang.IllegalStateException: Signature\|privileged permissions not in privapp-permissions whitelist: {com.quicinc.cne.CNEService…, org.codeaurora.ims…, com.qualcomm.qcrilmsgtunnel…, com.qti.dpmserviceapp…}`，每 ~5 秒重启一轮 system_server） | ① `device/nubia/nx569j/configs/privapp-permissions-qti.xml` 缺 `org.codeaurora.ims` 的三项权限（`READ_PRECISE_PHONE_STATE` / `INTERACT_ACROSS_USERS` / `SUBSTITUTE_NOTIFICATION_APP_NAME`）；② device.mk 把该 xml 装到 `$(TARGET_COPY_OUT_VENDOR)/etc/permissions/`，但 Android 9 `PermissionManagerService.hasPrivappWhitelistEntry()` 对非 vendor 包（这 4 个 app 在 `/system/priv-app`）**只查系统白名单**（`/system/etc/permissions`）——vendor 那份对 system 应用不生效，等于没写 | `apply_source_fixes.sh` 自动：给 qti xml 补 `org.codeaurora.ims`，并把 device.mk 里该 xml 的安装位置改到 `system/etc/permissions/`。已刷好的机器可以不重编：把修好的 xml 放进手机 `/system/etc/permissions/` 即可（TWRP 挂 system rw） |
| 32 | 开机后 Wi-Fi 显示「已连接，但无法连接到互联网」，网页实际能上 | LineageOS 默认用 `connectivitycheck.gstatic.com/generate_204` 做系统级连通性检测，国内不可达 → 网络被判为未验证 | `settings put global captive_portal_use_https 0`，并把 `captive_portal_http_url` / `captive_portal_https_url` / `captive_portal_fallback_url` 都改成国内可达的 204 地址（如 `http://connectivitycheck.platform.hicloud.com/generate_204`），重连 Wi-Fi。存于设置库，重启仍在；恢复出厂需重设 |

> 31 的临时绕过也可以在 ROM 的 `default.prop` 把 `ro.control_privapp_permissions=enforce` 改成 `log`，但正确修法是补全白名单并放对分区。

---

## 6. 已验证的完整构建记录

- 编译日期：2026-12-21
- 机器：Windows 11 + WSL2 Ubuntu 24.04（12 核宿主，WSL 16GB 内存 + 16GB swap，`-j4`）
- 完整编译步数：89,716（`m bacon`，首次全量）；中途踩坑与修复见上表
- 最终结果：`build completed successfully`，产物校验：
  - `lineage-16.0-20261221-UNOFFICIAL-nx569j.zip` — 649,441,454 bytes
  - SHA256 `9755523469e6010a3ed1fb944ed5091fca169eaf56e06ae4831ee9d4eb9bc829`
  - MD5 `b0322b18b59792b3e66ed52970703130`
  - zip 内包含 `system.new.dat.br`、`boot.img`、`system.transfer.list`、`META-INF` 签名，`unzip -t` 无错误
- 刷入方式：用 TWRP 3.7.0_9 刷入 **`scripts/fix_ota_zip.py` 处理后的 `-twrp.zip`**（原版 zip 会被 TWRP 的断言大小写 / `bootdevice` 路径坑住，见 5.5 第 29、30 条）；首次刷入前先在 TWRP 里 Format Data

---

## 7. 参考

- LineageOS 官方构建文档：https://wiki.lineageos.org/devices/ （通用 Android 9 构建流程）
- 设备树/内核/vendor：https://github.com/HighwayStar
  - `android_device_nubia_nx569j`（分支 `lineage-16.0`）
  - `android_kernel_nubia_msm8976`（分支 `lineage-16.0`）
  - `android_vendor_nubia`（分支 `lineage-16.0`）
- TWRP 自编译完整修复集：https://github.com/gaungdan/android_device_nubia_nx569j_twrp
- 本工程 ROM Release：https://github.com/gaungdan/android_nx569j_los16/releases/tag/lineage-16.0-20261221
