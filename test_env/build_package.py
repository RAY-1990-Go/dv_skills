#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 dv_skills.skill 打包文件（zip）。

打包内容：SKILL.md、README.md、references/*.md、test/*.md
不包含：test_env/（质量工具）、dv_skills.skill 自身
"""
import os
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "dv_skills.skill")
INCLUDE_FILES = ("SKILL.md", "README.md")
INCLUDE_DIRS = ("references", "test")

entries = []
for name in INCLUDE_FILES:
    path = os.path.join(ROOT, name)
    if not os.path.isfile(path):
        sys.exit("缺少文件: %s" % name)
    entries.append(path)

for folder in INCLUDE_DIRS:
    folder_path = os.path.join(ROOT, folder)
    if not os.path.isdir(folder_path):
        sys.exit("缺少目录: %s" % folder)
    for name in sorted(os.listdir(folder_path)):
        if name.endswith(".md"):
            entries.append(os.path.join(folder_path, name))

with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as zf:
    for path in entries:
        arcname = os.path.relpath(path, ROOT).replace(os.sep, "/")
        info = zipfile.ZipInfo(arcname, date_time=(2026, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        with open(path, "rb") as fh:
            # 统一为 LF，避免 Windows 工作区（CRLF）打出的包与 Linux 检出不一致
            data = fh.read().replace(b"\r\n", b"\n")
        zf.writestr(info, data)

print("已生成 %s" % OUT)
print("条目数: %d，大小: %.1f KB" % (len(entries), os.path.getsize(OUT) / 1024.0))
