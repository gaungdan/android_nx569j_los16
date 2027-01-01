#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""修复编译产物 lineage-*.zip，使其可被 TWRP（3.7.0_9，nx569j）直接刷入。

真机（NX569H + TWRP 3.7.0_9）实测踩到两个问题，都在 updater-script 里：

1) 设备断言大小写不匹配（E3004）
   releasetools 生成的 assert 写死大写 NX569J/NX569H，但 TWRP 里
   ro.product.device / ro.build.product 是 device tree 名 nx569j（小写），
   assert 直接 abort：
     E3004: This package is for device: NX569J,NX569H; this device is nx569j.

2) 块设备路径在 TWRP 下不存在（E1001）
   updater-script 使用 /dev/block/bootdevice/by-name/...（fstab 写法），
   而 TWRP（android-9 底座）只有 /dev/block/by-name/...，不会创建 bootdevice 目录，
   block_image_update() / package_extract_file(boot.img) 找不到设备而失败。

本脚本只改 zip 里的 META-INF/com/google/android/updater-script：
  - 删除含 ro.product.device / E3004 的 assert(...) 语句（可跨行）
  - /dev/block/bootdevice/by-name/  ->  /dev/block/by-name/
其余条目原样拷贝（保留各自压缩方式）。
TWRP 默认不校验 zip 签名，所以重打包不需要重新 signapk。

用法:
    python3 scripts/fix_ota_zip.py backup/out/lineage-16.0-YYYYMMDD-UNOFFICIAL-nx569j.zip
输出:
    同目录 lineage-...-twrp.zip（并生成 .md5 / .sha256）
"""

import hashlib
import os
import re
import sys
import zipfile

UPDATER = 'META-INF/com/google/android/updater-script'
BOOTDEVICE_PREFIX = '/dev/block/bootdevice/by-name/'
BYNAME_PREFIX = '/dev/block/by-name/'


def strip_device_asserts(text):
    """删除含 ro.product.device 的设备断言 assert(...) 语句（可能跨行）。

    返回 (新文本, 删除的语句数)。
    """
    out = []
    removed = 0
    i = 0
    n = len(text)
    start_re = re.compile(r'(?m)^[ \t]*assert\(')
    while True:
        m = start_re.search(text, i)
        if not m:
            out.append(text[i:])
            break
        j = m.end() - 1  # 指向 'assert(' 的左括号
        depth = 0
        while j < n:
            c = text[j]
            if c == '"':
                # 跳过字符串字面量（里面的括号/分号不算）
                j += 1
                while j < n and text[j] != '"':
                    if text[j] == '\\':
                        j += 1
                    j += 1
                j += 1
                continue
            if c == '(':
                depth += 1
            elif c == ')':
                depth -= 1
                if depth == 0:
                    j += 1
                    break
            j += 1
        # 吃到该行行尾（分号等）和换行
        while j < n and text[j] not in '\r\n':
            j += 1
        while j < n and text[j] in '\r\n':
            j += 1
        stmt = text[m.start():j]
        if 'ro.product.device' in stmt or 'E3004' in stmt:
            out.append(text[i:m.start()])
            removed += 1
            i = j
        else:
            # 其它 assert 保留，从 m.end() 继续找下一条
            out.append(text[i:m.end()])
            i = m.end()
    return ''.join(out), removed


def digest(path, algo):
    h = algo()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    src = sys.argv[1]
    if not os.path.isfile(src):
        print('[ERR] 找不到文件:', src)
        return 2
    base, ext = os.path.splitext(src)
    dst = src if base.endswith('-twrp') else base + '-twrp' + ext

    zin = zipfile.ZipFile(src)
    if UPDATER not in zin.namelist():
        print('[ERR] zip 里没有 %s（不是 OTA 包？）' % UPDATER)
        return 1

    script = zin.read(UPDATER).decode('utf-8')
    new_script, n_assert = strip_device_asserts(script)
    n_path = new_script.count(BOOTDEVICE_PREFIX)
    new_script = new_script.replace(BOOTDEVICE_PREFIX, BYNAME_PREFIX)
    print('删除设备断言 assert: %d 条 | bootdevice 路径替换: %d 处' % (n_assert, n_path))
    if n_assert == 0 and n_path == 0:
        print('[WARN] updater-script 没有可改的内容，仍原样输出')

    zout = zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED)
    for item in zin.infolist():
        zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
        zi.compress_type = item.compress_type
        zi.external_attr = item.external_attr
        with zout.open(zi, 'w') as f:
            if item.filename == UPDATER:
                f.write(new_script.encode('utf-8'))
            else:
                with zin.open(item.filename) as fs:
                    while True:
                        b = fs.read(1024 * 1024)
                        if not b:
                            break
                        f.write(b)
    zout.close()
    zin.close()

    # 校验文件（与 collect_outputs.sh 命名一致）
    with open(dst + '.md5', 'w') as f:
        f.write('%s  %s\n' % (digest(dst, hashlib.md5), os.path.basename(dst)))
    with open(dst + '.sha256', 'w') as f:
        f.write('%s  %s\n' % (digest(dst, hashlib.sha256), os.path.basename(dst)))
    print('[OK]', dst)
    return 0


if __name__ == '__main__':
    sys.exit(main())
