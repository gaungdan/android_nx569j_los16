# TWRP Recovery 自编译说明（Nubia Z17 mini / NX569J / NX569H）

> 完整可复现的 TWRP 3.7.0_9 编译修复集（含 12 个仓库补丁、305 个 disabled Android.bp 模块、
> frameworks/base 桩、libcryptfs_hw 依赖修复等）在独立仓库：
> **https://github.com/gaungdan/android_device_nubia_nx569j_twrp**
>
> 本仓库只保留与 TWRP 相关的启动脚本和产品配置（`scripts/twrp/`、`config/twrp_patch/`），
> 以及下面对坑点的汇总。若你只需要编 ROM，可以完全忽略本页。

## 已验证结果（2026-12-16）

- 产物：`recovery.img`（23,281,664 字节），TWRP 版本 `3.7.0_9`（Pie / android-9.0.0_r47 底座）
- sha256 前缀：`ed036355...`（完整校验见 TWRP 仓库 `prebuilt/`）

## 源码树获取（注意 repo 的坑！）

```bash
# 关键：TWRP 树放在 ws/twrp 时，绝对不能在 ws/twrp 里直接 repo init！
# repo 会向上找到 ws/.repo 并把 LOS16 的 manifest 改写成 TWRP 的。
cd ws
mv .repo .repo.los16tmp        # 先临时移走 LOS16 的 .repo
mkdir -p twrp && cd twrp
repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni.git -b twrp-9.0
# 按 TWRP 仓库 manifest/nx569j.xml 配置 local_manifests
repo sync -c -j4
cd .. && mv .repo.los16tmp .repo   # 还原 LOS16 的 .repo
```

设备树本身已适配 TWRP（`BoardConfig.mk` 已 include `twrp.mk`，`TW_THEME=portrait_hdpi`、
`TW_INCLUDE_CRYPTO=true`、`TW_INPUT_BLACKLIST="hbtp_vm"`）。需要额外补：
`omni_nx569j.mk`、`AndroidProducts.mk`、`vendorsetup.sh`（见 `config/twrp_patch/`，
由 `scripts/twrp/apply_twrp_patch.sh` 幂等写入）。

## 编译

```bash
bash scripts/twrp/start_twrp.sh 4      # 后台 tmux 编译，产物 ws/twrp/out/target/product/nx569j/recovery.img
```

## TWRP 编译踩过的坑（摘要）

| # | 现象 | 原因 | 解决 |
|---|------|------|------|
| 1 | 内核 dtc 报 `multiple definition of yylloc` | GCC 13 默认 `-fno-common` | `dtc-lexer.lex.c_shipped` 里 `YYLTYPE yylloc;` → `extern YYLTYPE yylloc;` |
| 2 | soong `Fatalln: System doesn't support either C.UTF-8 or en_US.UTF-8` / lunch 说没这个 product | Ubuntu 24.04 只有 `C.utf8` | `sudo locale-gen en_US.UTF-8` |
| 3 | keystore 编不过：缺 `IKeyAttestationApplicationIdProvider` 等 AIDL | TWRP 精简 manifest 裁剪了 frameworks/base 部分文件 | 从完整树补 AIDL 文件 + Android.bp filegroup + libs/services（见 TWRP 仓库补丁） |
| 4 | header-abi-dumper 启动失败：缺 `libncurses.so.5` | Ubuntu 24.04 已移除 | 从 focal 提取 `libtinfo5`/`libncurses5` 到 `tools/libtinfo5` 并设置 `LD_LIBRARY_PATH` |
| 5 | `libcryptfs_hw` 依赖 `generated_kernel_headers` 失败 | 精简树无完整内核头生成目标 | 去掉该依赖，使用内核 `usr/include` 副本作为 local_include_dirs（见 TWRP 仓库） |
| 6 | sepolicy `neverallow` 编译失败 | QCOM legacy sepolicy 与 Android 9 冲突 | `BoardConfig.mk` 追加 `SELINUX_IGNORE_NEVERALLOWS := true`（已在本仓库 apply 脚本里） |
| 7 | 大量无关模块依赖缺失 | minimal manifest 裁剪 | `ALLOW_MISSING_DEPENDENCIES=true` + 按需用 `disable_module_by_name.py` / `surgical_disable.py` 注释模块（共 305 个，清单见 TWRP 仓库） |
| 8 | `m` 不能 nice/ionice 直接执行 | `m` 是 envsetup 定义的 bash 函数 | `nice -n 19 ionice -c 3 bash -c "source build/envsetup.sh; lunch ...; m ..."` |
| 9 | 日志文件 0 字节 | `exec > >(tee -a log)` 进程替换在此环境下异常 | 改为 `main() | tee -a "$LOG"`，用 `PIPESTATUS[0]` 取返回码 |
| 10 | 编译时 PATH 被 Windows 路径污染 | 宿主 IDE/沙箱注入带冒号的 PATH | 脚本里重建干净 PATH |

## 官方下载的 TWRP 镜像说明

网上流传的 `twrp-3.7.0_9-0-nx569j.img` / `3.6.2_9`（dl.twrp.me 校验通过）虽然文件名带 `_9`，
但 ramdisk 里是 `ro.build.version.release=7.1.2 / sdk=25`，并非真正的 Pie 底座；自编译版本才是
android-9.0.0_r47 底座。刷 LOS16 两者都能用，但解密 Pie 加密 /data 建议用自编译版。
