#!/bin/bash
# 对已同步的源码树应用编译必需的修复（幂等，可重复执行）：
#   1. 内核 dtc yylloc 多重定义（Ubuntu 24.04 GCC 13 默认 -fno-common）
#   2. ws/twrp 目录标记 .find-ignore（避免 LOS16 的 soong 扫描到 TWRP 树报模块重复定义）
#   3. chromium-webview 4 个架构的 webview.apk 实际拉取 Git LFS 对象（否则是 134 字节指针文件，
#      OTA 打包时 signapk 报 zip END header not found）
#   4. 设备树 privapp 权限白名单（Android 9 privapp-permissions 校验；缺失会导致首次开机
#      system_server 反复崩溃、卡在开机动画）：
#      a) configs/privapp-permissions-qti.xml 补上 org.codeaurora.ims 三项权限
#      b) device.mk 里该 xml 从 /vendor/etc/permissions 改装到 system/etc/permissions
#         （Android 9 hasPrivappWhitelistEntry()：非 vendor 包只查系统白名单，vendor 那份
#          对 /system/priv-app 下的应用不生效）
#
# 用法: bash scripts/apply_source_fixes.sh
set -e
ROOT="${NX569_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS="$ROOT/ws"
export NX569_ROOT="$ROOT"
RUN() { env -u LD_PRELOAD -u LD_LIBRARY_PATH "$@"; }

[ -d "$WS" ] || { echo "[ERR] 工作区不存在: $WS，请先运行 scripts/sync_source.sh"; exit 1; }

echo "=== [1/4] 内核 dtc yylloc 修复 ==="
KERNEL_DTC="$WS/kernel/nubia/msm8976/scripts/dtc/dtc-lexer.lex.c_shipped"
if [ -f "$KERNEL_DTC" ]; then
  if grep -q '^YYLTYPE yylloc;' "$KERNEL_DTC"; then
    sed -i 's/^YYLTYPE yylloc;/extern YYLTYPE yylloc;/' "$KERNEL_DTC"
    echo "[PATCH] 已修复 $KERNEL_DTC"
  else
    echo "[OK] 已修复过或格式不同: $(grep -n 'yylloc;' "$KERNEL_DTC" | head -1)"
  fi
else
  echo "[WARN] 未找到 $KERNEL_DTC（内核仓库未同步？）"
fi

echo "=== [2/4] ws/twrp/.find-ignore ==="
if [ -d "$WS/twrp" ]; then
  touch "$WS/twrp/.find-ignore"
  echo "[OK] 已创建 $WS/twrp/.find-ignore（LOS16 soong 会跳过该目录）"
else
  echo "[INFO] 没有 ws/twrp 目录，跳过"
fi

echo "=== [3/4] chromium-webview Git LFS 拉取 ==="
if ! command -v git-lfs >/dev/null 2>&1; then
  echo "[WARN] 未安装 git-lfs，跳过。请先 sudo apt-get install -y git-lfs 后重跑"
else
  for arch in arm64 arm x86_64 x86; do
    D="$WS/external/chromium-webview/prebuilt/$arch"
    [ -d "$D" ] || { echo "[INFO] 缺少 $D，跳过"; continue; }
    SIZE=$(stat -c%s "$D/webview.apk" 2>/dev/null || echo 0)
    if [ "$SIZE" -gt 1000000 ]; then
      echo "[OK] $arch/webview.apk 已是完整 APK ($SIZE bytes)"
    else
      echo "[PULL] $arch/webview.apk 是 LFS 指针 ($SIZE bytes)，执行 git lfs pull ..."
      (cd "$D" && RUN git -c http.sslCAInfo=/etc/ssl/certs/ca-certificates.crt lfs pull)
      SIZE=$(stat -c%s "$D/webview.apk" 2>/dev/null || echo 0)
      [ "$SIZE" -gt 1000000 ] || { echo "[ERR] $arch/webview.apk 拉取失败 (仍为 $SIZE bytes)"; exit 1; }
      echo "[OK] $arch/webview.apk 已下载 ($SIZE bytes)"
    fi
  done
fi

echo "=== [4/4] 设备树 privapp 权限白名单 ==="
DEVTREE="$WS/device/nubia/nx569j"
QTI_XML="$DEVTREE/configs/privapp-permissions-qti.xml"
if [ -f "$QTI_XML" ]; then
  if grep -q 'org.codeaurora.ims' "$QTI_XML"; then
    echo "[OK] $QTI_XML 已包含 org.codeaurora.ims"
  else
    python3 - "$QTI_XML" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
entry = '''    <privapp-permissions package="org.codeaurora.ims">
        <permission name="android.permission.READ_PRECISE_PHONE_STATE"/>
        <permission name="android.permission.INTERACT_ACROSS_USERS"/>
        <permission name="android.permission.SUBSTITUTE_NOTIFICATION_APP_NAME"/>
    </privapp-permissions>

'''
if 'org.codeaurora.ims' not in s and '</permissions>' in s:
    s = s.replace('</permissions>', entry + '</permissions>')
    open(p, 'w', encoding='utf-8').write(s)
PY
    echo "[PATCH] 已在 $QTI_XML 补上 org.codeaurora.ims 白名单（3 项权限）"
  fi
else
  echo "[WARN] 未找到 $QTI_XML（设备树未同步？）"
fi

DEVMK="$DEVTREE/device.mk"
if [ -f "$DEVMK" ]; then
  if grep -q 'privapp-permissions-qti.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/' "$DEVMK"; then
    sed -i 's#$(LOCAL_PATH)/configs/privapp-permissions-qti.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/privapp-permissions-qti.xml#$(LOCAL_PATH)/configs/privapp-permissions-qti.xml:system/etc/permissions/privapp-permissions-qti.xml#' "$DEVMK"
    echo "[PATCH] device.mk: privapp-permissions-qti.xml 改安装到 system/etc/permissions（Android 9 系统应用只查系统白名单）"
  else
    echo "[OK] device.mk 已处理或格式不同（跳过）"
  fi
else
  echo "[WARN] 未找到 $DEVMK（设备树未同步？）"
fi

echo
echo "✅ 源码修复已全部应用"
