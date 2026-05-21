#!/bin/bash
# test_trigger.sh - 技能触发条件测试
# 100分制

SKILL_FILE="/root/.openclaw/workspace/dv_skills/SKILL.md"
SCORE=100
ERRORS=()

# 检查 description 不包含具体工具/厂商锁定词汇
# 列出可能的锁定词汇（不一定是错误，但需要检查）
locked_terms=("Synopsys" "Cadence" "Mentor" "Synopsys" "Verisity" "Specman" "e" "Specman" "VManager" "DVT" " Verdi " "VC" "DC")
found_locked=()
for term in "${locked_terms[@]}"; do
    if grep -qi "$term" "$SKILL_FILE"; then
        found_locked+=("$term")
    fi
done

# 注意：EDAKit使用是合理的（VCS/Questa/Verdi是行业标准术语）
# 检查是否有厂商绑定问题
vendor_specific=()
[[ -n $(grep -iE "synopsys|cadence|mentor" "$SKILL_FILE" | grep -vE "VCS|Questa|Verdi|NCSim" || true) ]] && vendor_specific+=("potential vendor lock-in terms")

# 检查描述是否面向方法论（包含方法论关键词）
methodology_terms=("验证方法|验证流程|测试点|覆盖率|随机|约束|验证计划|评审|sign-off")
has_methodology=0
for term in "${methodology_terms[@]}"; do
    if grep -qE "$term" "$SKILL_FILE"; then
        has_methodology=1
        break
    fi
done
if [[ $has_methodology -eq 0 ]]; then
    ERRORS+=("Description lacks methodology focus")
    SCORE=$((SCORE - 15))
fi

# 检查技能定位清晰（包含验证领域关键词）
domain_terms=("UVM|SystemVerilog|EDA|验证|仿真|断言")
has_domain=0
for term in "${domain_terms[@]}"; do
    if grep -qE "$term" "$SKILL_FILE"; then
        has_domain=1
        break
    fi
done
if [[ $has_domain -eq 0 ]]; then
    ERRORS+=("Skill domain not clearly defined")
    SCORE=$((SCORE - 15))
fi

# 检查 trigger 场景是否合理
if ! grep -qE "trigger|触发" "$SKILL_FILE"; then
    ERRORS+=("No clear trigger conditions defined")
    SCORE=$((SCORE - 10))
fi

# 确保分数不低于0
[[ $SCORE -lt 0 ]] && SCORE=0

# 输出结果
echo "=== Test 5: Trigger Conditions ==="
echo "SCORE: $SCORE/100"
if [[ ${#ERRORS[@]} -gt 0 ]]; then
    echo "ERRORS:"
    for e in "${ERRORS[@]}"; do
        echo "  - $e"
    done
fi

exit 0