#!/usr/bin/env python3
"""把 Android.bp 中从指定行开始的模块块用 /* */ 注释掉（soong 支持 C 风格注释）。
用法: surgical_disable.py <file> <start_line(1-based)>"""
import sys

path, start = sys.argv[1], int(sys.argv[2])
lines = open(path, encoding='utf-8', errors='ignore').read().split('\n')
i = start - 1
# 找到块的 '{' 并跟踪嵌套深度（处理字符串里的括号过于复杂，blueprint 文件里极少出现）
depth = 0
end = None
for j in range(i, len(lines)):
    line = lines[j]
    if end is None and '{' in line:
        depth += line.count('{') - line.count('}')
        end = j  # 占位
        continue
    if end is not None:
        depth += line.count('{') - line.count('}')
        if depth <= 0:
            end = j
            break
if end is None:
    sys.exit('未找到块结束')
# 检查目标行是否已是注释开头
seg = '\n'.join(lines[i:end + 1])
if '/*' in seg and '*/' in seg:
    print(f'{path}: 目标块似乎已包含注释，跳过')
    sys.exit(0)
out = lines[:i] + ['/* ==== disabled: deps pruned by minimal manifest ==== */',
                   '/*'] + lines[i:end + 1] + ['*/'] + lines[end + 1:]
open(path, 'w', encoding='utf-8').write('\n'.join(out))
print(f'OK: {path} 行 {i+1}-{end+1} 已注释')
