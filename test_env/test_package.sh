#!/usr/bin/env bash
# test_package.sh - dv_skills.skill 与仓库内容一致性检查
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
PKG="$ROOT_DIR/dv_skills.skill"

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

echo "=== Test 7: 打包一致性 ==="

if [ ! -f "$PKG" ]; then
    check "dv_skills.skill 存在" 1 "缺失，请运行 python3 test_env/build_package.py"
    finish
fi
check "dv_skills.skill 存在" 0

OUT=$("$PY" - "$ROOT_DIR" <<'PY'
import os
import sys
import zipfile

root = sys.argv[1]
pkg = os.path.join(root, 'dv_skills.skill')
expected = ['SKILL.md', 'README.md']
for d in ('references', 'test'):
    expected += ['%s/%s' % (d, n)
                 for n in sorted(os.listdir(os.path.join(root, d)))
                 if n.endswith('.md')]

problems = []
with zipfile.ZipFile(pkg) as zf:
    names = zf.namelist()
    for name in names:
        if name.endswith('.skill'):
            problems.append('包内含嵌套 .skill: %s' % name)
        if name.startswith('test_env'):
            problems.append('包内含 test_env: %s' % name)
        path = os.path.join(root, name)
        if not os.path.isfile(path):
            problems.append('包内条目在仓库中不存在: %s' % name)
        else:
            # 包内统一为 LF；工作区可能是 CRLF，比较前先归一化
            disk = open(path, 'rb').read().replace(b'\r\n', b'\n')
            if zf.read(name) != disk:
                problems.append('包内容与仓库不一致: %s' % name)
    for name in expected:
        if name not in names:
            problems.append('缺少条目: %s' % name)

if problems:
    for p in problems[:10]:
        print(p)
    sys.exit(1)
print('包内容与仓库一致，共 %d 条目' % len(names))
PY
)
check "包内容与仓库一致（无缺失、无嵌套、无 test_env）" $? "$(echo "$OUT" | head -3 | tr '\n' ' ')"

finish
