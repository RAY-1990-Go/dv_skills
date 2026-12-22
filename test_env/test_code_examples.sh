#!/usr/bin/env bash
# test_code_examples.sh - 代码示例结构检查与已知错误模式回归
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

echo "=== Test 3: 代码示例结构与错误模式 ==="

# 1) 结构配对 + 类内 always + 代码块里混 Markdown 表格
OUT=$("$PY" - "$ROOT_DIR" <<'PY'
import glob, io, os, re, sys

root = sys.argv[1]
files = sorted(glob.glob(os.path.join(root, 'references', '*.md')) +
               glob.glob(os.path.join(root, 'test', '*.md')))
SV_LANGS = {'systemverilog', 'sv', 'verilog'}
problems, blocks = [], 0

def strip_lang(line):
    m = re.match(r'^```\s*([A-Za-z0-9_+-]*)', line)
    return (m.group(1).lower() if m else '')

for path in files:
    rel = os.path.relpath(path, root)
    lines = io.open(path, encoding='utf-8').read().splitlines()
    in_block, lang, buf, start = False, '', [], 0
    for idx, line in enumerate(lines, 1):
        if line.startswith('```'):
            if not in_block:
                in_block, lang, buf, start = True, strip_lang(line), [], idx
            else:
                in_block = False
                if lang in SV_LANGS:
                    blocks += 1
                    text = '\n'.join(buf)
                    # 结构配对（extern/pure 原型没有 endxxx，故不计入）
                    MOD = r'(?:virtual\s+|static\s+|protected\s+|local\s+|automatic\s+)*'
                    for kw, endkw in (('module', 'endmodule'), ('class', 'endclass'),
                                      ('function', 'endfunction'), ('task', 'endtask')):
                        a = len(re.findall(r'^\s*%s%s\b' % (MOD, kw), text, re.M))
                        b = len(re.findall(r'^\s*%s\b' % endkw, text, re.M))
                        if a != b:
                            problems.append('%s:%d %s/%s 数量不匹配 (%d/%d)'
                                            % (rel, start, kw, endkw, a, b))
                    # 标识符里混入中文（乱码回归）：只看代码本身，先去掉注释与字符串
                    for off, code in enumerate(buf):
                        body = re.sub(r'"[^"]*"', '', code.split('//')[0])
                        if re.search(r'[A-Za-z_][A-Za-z0-9_]*[\u4e00-\u9fff]', body):
                            problems.append('%s:%d 标识符中混入中文（疑似乱码）'
                                            % (rel, start + off + 1))
                    # 类作用域内出现 always 块（非法）
                    depth = 0
                    for off, code in enumerate(buf):
                        if re.match(r'^\s*class\b', code):
                            depth += 1
                        elif re.match(r'^\s*endclass\b', code):
                            depth = max(0, depth - 1)
                        elif depth > 0 and re.match(r'^\s*always(_ff|_comb|_latch)?\b', code):
                            problems.append('%s:%d 类作用域内出现 always 块'
                                            % (rel, start + off + 1))
                    # SV 代码块里不应混入 Markdown 表格
                    for off, code in enumerate(buf):
                        if re.match(r'^\s*\|.+\|', code):
                            problems.append('%s:%d SV 代码块内混入表格行'
                                            % (rel, start + off + 1))
                            break
            continue
        if in_block:
            buf.append(line)
    if in_block:
        problems.append('%s: 代码围栏未闭合' % rel)

if problems:
    for p in problems[:15]:
        print(p)
    if len(problems) > 15:
        print('... 其余 %d 处省略' % (len(problems) - 15))
    sys.exit(1)
print('%d 个 SV 代码块结构配对正常，无类内 always、无表格混入' % blocks)
PY
)
check "SV 代码块结构配对与上下文合法" $? "$(echo "$OUT" | head -3 | tr '\n' ' ')"

# 2) 已知错误模式回归（这些写法曾经出过错，禁止再出现）
OUT=$("$PY" - "$ROOT_DIR" <<'PY'
import glob, io, os, re, sys

root = sys.argv[1]
files = sorted(glob.glob(os.path.join(root, 'references', '*.md')) +
               glob.glob(os.path.join(root, 'test', '*.md')))
patterns = [
    (r'\|\|\s*1\s*\)',              '恒真断言 (x || 1)'),
    (r'uvm_phase::m_current_phase', '不存在的 API uvm_phase::m_current_phase'),
    (r'phase_(raised|dropped)\s*\(', '不存在的 objection 回调'),
    (r'create_power_domain\s+-name', 'UPF 语法错误 create_power_domain -name'),
    (r'associate_power_supply',      '不存在的 UPF 命令 associate_power_supply'),
    (r'WID\s*==\s*0',                '错误的 WID 约束（AXI4 无 WID）'),
    (r'coverpoint\s+\$past\(',       'coverpoint 表达式中使用 $past'),
    (r'DQ\.Valid|signal within|domain_B\.input', '伪 SVA 语法'),
]
hits = []
for path in files:
    rel = os.path.relpath(path, root)
    for i, line in enumerate(io.open(path, encoding='utf-8'), 1):
        # 表格里会以"错误写法"的形式引用反例，属于文档说明，不算违规
        if line.lstrip().startswith('|'):
            continue
        for pat, desc in patterns:
            if re.search(pat, line):
                hits.append('%s:%d %s' % (rel, i, desc))
if hits:
    for h in hits[:15]:
        print(h)
    sys.exit(1)
print('未发现历史错误模式')
PY
)
check "历史错误模式（恒真断言/伪 API/伪 UPF 等）未复现" $? "$(echo "$OUT" | head -3 | tr '\n' ' ')"

# 3) 代码示例体量（防止文档被删空）
COUNT=$(grep -rc '^```\(systemverilog\|sv\|verilog\)' "$ROOT_DIR"/references/*.md 2>/dev/null | awk -F: '{s+=$2} END{print s+0}')
[ "$COUNT" -ge 80 ]; check "SV 代码块数量 >= 80（实际 $COUNT）" $? "示例过少"

# 4) 环境里有 verilator/slang 时做语法抽查，否则明确跳过
if command -v verilator >/dev/null 2>&1; then
    echo "[INFO] 检测到 verilator，可扩展接入语法检查（当前仅记录）"
elif command -v slang >/dev/null 2>&1; then
    echo "[INFO] 检测到 slang，可扩展接入语法检查（当前仅记录）"
else
    echo "[SKIP] 未安装 verilator/slang，跳过编译级检查（结构检查已覆盖）"
fi

finish
