#!/usr/bin/env python3
"""按模块名禁用 Android.bp 中的模块块（注释包裹）。
用法: disable_module_by_name.py <file> <module_name> [<module_name>...]"""
import sys

path = sys.argv[1]
targets = sys.argv[2:]
lines = open(path, encoding='utf-8').read().split('\n')

def find_block(idx_name):
    """idx_name 指向 name: "X" 行; 向上找模块类型行, 向下找配对 }"""
    start = idx_name
    while start > 0 and '{' not in lines[start]:
        start -= 1
    depth = 0; end = None
    for j in range(start, len(lines)):
        depth += lines[j].count('{') - lines[j].count('}')
        if depth <= 0:
            end = j; break
    return start, end

out = []; i = 0; disabled = []
while i < len(lines):
    t = None
    for n in targets:
        if f'name: "{n}"' in lines[i]:
            t = n; break
    if t:
        s, e = find_block(i)
        if '/*' in '\n'.join(lines[s:e+1]):
            out.append(lines[i]); i += 1; continue
        out.append(f'/* disabled: {t} (deps pruned) */'); out.append('/*')
        out.extend(lines[s:e+1]); out.append('*/')
        disabled.append(t); i = e + 1; continue
    out.append(lines[i]); i += 1

open(path, 'w', encoding='utf-8').write('\n'.join(out))
print(f'{path}: 已禁用 {disabled if disabled else "无"}')
