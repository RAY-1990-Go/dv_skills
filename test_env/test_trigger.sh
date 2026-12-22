#!/usr/bin/env bash
# test_trigger.sh - 技能触发条件与定位检查
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
SKILL_FILE="$ROOT_DIR/SKILL.md"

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

echo "=== Test 5: 触发条件 ==="

FM=$(awk 'NR==1 && $0=="---"{inside=1; next} inside && $0=="---"{exit} inside{print}' "$SKILL_FILE")
DESC=$(echo "$FM" | awk '/^description:/{d=1; sub(/^description:[[:space:]]*[|>]?[[:space:]]*/,""); if($0!="") print; next} d && /^[^[:space:]]/{d=0} d{sub(/^[[:space:]]+/,""); print}')

[ -n "$DESC" ]; check "description 存在" $? "description 为空"

SCENES=$(echo "$DESC" | grep -cE '^[[:space:]]*\([0-9]+\)')
[ "$SCENES" -ge 4 ]; check "触发场景 >= 4 条（实际 $SCENES）" $? "触发场景过少"

echo "$DESC" | grep -qE 'UVM|SystemVerilog|仿真|EDA|验证'
check "description 点明验证领域" $? "缺少领域关键词"

echo "$DESC" | grep -qE 'AXI|CDC|RAL|覆盖率|UVM|断言|寄存器'
check "description 包含具体技术名词（避免泛化触发）" $? "只有泛化描述"

if echo "$DESC" | grep -qiE 'Synopsys|Cadence|Mentor'; then
    VENDOR=1
else
    VENDOR=0
fi
check "description 无厂商锁定（VCS/Questa/Verdi 属标准术语）" $VENDOR "出现厂商名"

echo "$DESC" | grep -qiE 'VCS|Questa|Verdi|EDA'
check "description 覆盖工具链场景" $? "未提及工具链"

# 明确能力边界，避免被当成"什么都能做"
grep -qE '不能做的事|❌|不做' "$SKILL_FILE"
check "SKILL.md 写明能力边界（不能做的事）" $? "缺少边界说明"

# 执行流程可落地：必须有阶段化流程与交付物
grep -qE '^## Execution Flow' "$SKILL_FILE"
check "SKILL.md 有 Execution Flow" $? "缺少执行流程"
grep -qE 'Phase [0-9]' "$SKILL_FILE"
check "执行流程按 Phase 分阶段" $? "无阶段划分"

finish
