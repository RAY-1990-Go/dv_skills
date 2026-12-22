#!/usr/bin/env bash
# test_sensitive_info.sh - 敏感信息与可移植性扫描
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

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

echo "=== Test 6: 敏感信息扫描 ==="

OUT=$("$PY" - "$ROOT_DIR" <<'PY'
import glob, io, os, re, sys

root = sys.argv[1]
files = sorted(glob.glob(os.path.join(root, 'SKILL.md')) +
               glob.glob(os.path.join(root, 'README.md')) +
               glob.glob(os.path.join(root, 'references', '*.md')) +
               glob.glob(os.path.join(root, 'test', '*.md')))

checks = {
    '绝对路径（/root、/home、盘符）': re.compile(r'/root/|/home/[a-z]|[A-Za-z]:.{1,2}Users'),
    '内网 IP': re.compile(r'\b(10\.\d{1,3}|172\.(1[6-9]|2\d|3[01])\.\d{1,3}|192\.168)\.\d{1,3}\b'),
    '邮箱': re.compile(r'[\w.+-]+@[\w-]+\.[\w.]+'),
    '密钥/Token': re.compile(r'ghp_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY|password\s*[:=]\s*\S+', re.I),
    '内部/版权标记': re.compile(r'版权所有|机密|内部资料|芯片验证日记|IMA知识库'),
}

allow_email = re.compile(r'@(example\.com|users\.noreply\.github\.com)$')
problems = []

for path in files:
    rel = os.path.relpath(path, root)
    for i, line in enumerate(io.open(path, encoding='utf-8'), 1):
        for name, pat in checks.items():
            for m in pat.finditer(line):
                if name == '邮箱':
                    if allow_email.search(m.group(0)):
                        continue
                if name == '绝对路径' and '/home/' in line and 'usr' in line:
                    continue
                problems.append('%s:%d %s: %s' % (rel, i, name, m.group(0)[:60]))
        # 非 blockquote 的来源标注（blockquote 视为公开出处说明）
        if re.match(r'^\s*(来源|参考)[:：]', line):
            problems.append('%s:%d 行首来源标注: %s' % (rel, i, line.strip()[:60]))

if problems:
    for p in problems[:15]:
        print(p)
    if len(problems) > 15:
        print('... 其余 %d 处省略' % (len(problems) - 15))
    sys.exit(1)
print('未发现绝对路径/内网地址/密钥/内部版权标记')
PY
)
check "无敏感信息与硬编码路径" $? "$(echo "$OUT" | head -3 | tr '\n' ' ')"

# 文档内不出现被引用书籍的物理文件名（版权风险较低，但仍给出提示）
if grep -rqE '《UVM实战》|《UVM 实战》' "$ROOT_DIR"/references/*.md 2>/dev/null; then
    echo "[WARN] 文档提到《UVM实战》，请确认仅为引用说明、未大段复制原文"
else
    echo "[INFO] 未发现书籍原文引用标注"
fi

finish
