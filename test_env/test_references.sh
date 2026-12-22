#!/usr/bin/env bash
# test_references.sh - references 完整性、断言配对、锚点与编码检查
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
REF_DIR="$ROOT_DIR/references"

PY=""
for cand in python3 python; do
    if command -v "$cand" >/dev/null 2>&1 && "$cand" -c 'import sys' >/dev/null 2>&1; then
        PY="$cand"; break
    fi
done
[ -n "$PY" ] || { echo "[FAIL] 需要可用的 python3 或 python"; exit 1; }

PASS=0; FAIL=0; FAILED=()

check() {
    if [ "$2" -eq 0 ]; then
        PASS=$((PASS + 1)); printf '[PASS] %s\n' "$1"
    else
        FAIL=$((FAIL + 1)); FAILED+=("$1 -- ${3:-}")
        printf '[FAIL] %s -- %s\n' "$1" "${3:-}"
    fi
}

finish() {
    total=$((PASS + FAIL)); score=0
    [ "$total" -gt 0 ] && score=$((PASS * 100 / total))
    printf '\nRESULT: pass=%d fail=%d score=%d/100\n' "$PASS" "$FAIL" "$score"
    if [ "$FAIL" -gt 0 ]; then
        echo "FAILED CHECKS:"
        for d in "${FAILED[@]}"; do echo "  - $d"; done
        exit 1
    fi
    exit 0
}

echo "=== Test 2: references 完整性 ==="

[ -d "$REF_DIR" ]; check "references/ 目录存在" $? "$REF_DIR 缺失"

COUNT=$(find "$REF_DIR" -name '*.md' 2>/dev/null | wc -l | tr -d ' ')
[ "$COUNT" -ge 12 ]; check "参考文档数量 >= 12" $? "实际 $COUNT 篇"

SMALL=""
for f in "$REF_DIR"/*.md; do
    [ -f "$f" ] || continue
    size=$(wc -c < "$f" | tr -d ' ')
    [ "$size" -ge 500 ] || SMALL="$SMALL $(basename "$f")(${size}B)"
done
[ -z "$SMALL" ]; check "每篇文档内容非空（>= 500 字节）" $? "过小:$SMALL"

NO_H1=""
for f in "$REF_DIR"/*.md; do
    [ -f "$f" ] || continue
    grep -qE '^# ' "$f" || NO_H1="$NO_H1 $(basename "$f")"
done
[ -z "$NO_H1" ]; check "每篇文档有 H1 标题" $? "缺少 H1:$NO_H1"

# 断言配对：property 必须有 assert/assume，assert 必须有定义
OUT=$("$PY" - "$ROOT_DIR" <<'PY'
import glob, io, os, re, sys
root = sys.argv[1]
defined, used = {}, set()
for path in sorted(glob.glob(os.path.join(root, 'references', '*.md'))):
    for line in io.open(path, encoding='utf-8'):
        m = re.match(r'\s*property\s+(\w+)', line)
        if m:
            defined.setdefault(m.group(1), []).append(os.path.basename(path))
        for m2 in re.finditer(r'(?:assert|assume)\s+property\s*\(\s*(\w+)', line):
            used.add(m2.group(1))
missing = sorted(k for k in defined if k not in used)
unknown = sorted(k for k in used if k not in defined)
if missing:
    print('未被断言的 property: ' + ', '.join(missing))
if unknown:
    print('断言引用了未定义的 property: ' + ', '.join(unknown))
if missing or unknown:
    sys.exit(1)
print('%d 个 property 全部有对应断言' % len(defined))
PY
)
check "property 与 assert/assume 一一配对" $? "$(echo "$OUT" | head -2 | tr '\n' ' ')"

# TOC 锚点 / 重复 H2 / 编码与俄文乱码
OUT=$("$PY" - "$ROOT_DIR" <<'PY'
import glob, io, os, re, sys

root = sys.argv[1]
files = sorted(glob.glob(os.path.join(root, '*.md')) +
               glob.glob(os.path.join(root, 'references', '*.md')) +
               glob.glob(os.path.join(root, 'test', '*.md')))
problems = []

def slug(h):
    s = h.strip().lower().replace('`', '')
    s = re.sub(r'[^\w\u4e00-\u9fff\- ]', '', s)
    return s.replace(' ', '-')

for path in files:
    rel = os.path.relpath(path, root)
    try:
        text = io.open(path, encoding='utf-8').read()
    except UnicodeDecodeError as e:
        problems.append('%s: 不是合法 UTF-8 (%s)' % (rel, e))
        continue
    if '\ufffd' in text:
        problems.append('%s: 含替换字符 U+FFFD' % rel)
    for i, line in enumerate(text.splitlines(), 1):
        if re.search(r'[\u0400-\u04ff]', line):
            problems.append('%s:%d: 含西里尔字母（疑似乱码）' % (rel, i))
    heads = {}
    for line in text.splitlines():
        m = re.match(r'(#{1,6})\s+(.*)', line)
        if not m:
            continue
        level, title = len(m.group(1)), m.group(2)
        heads.setdefault(slug(title), 0)
        heads[slug(title)] += 1
        if level == 2 and heads[slug(title)] > 1:
            problems.append('%s: 重复的二级标题 "%s"' % (rel, title.strip()))
    for m in re.finditer(r'\]\(#([^)]+)\)', text):
        anchor = m.group(1).strip()
        if anchor not in heads:
            problems.append('%s: TOC 锚点失效 -> #%s' % (rel, anchor))

if problems:
    for p in problems[:15]:
        print(p)
    if len(problems) > 15:
        print('... 其余 %d 处省略' % (len(problems) - 15))
    sys.exit(1)
print('锚点、标题唯一性、编码均正常')
PY
)
check "TOC 锚点/二级标题唯一/编码正常" $? "$(echo "$OUT" | head -3 | tr '\n' ' ')"

finish
