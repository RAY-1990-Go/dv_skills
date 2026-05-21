#!/bin/bash
# test_coverage.sh - 内容覆盖率测试
# 100分制

REF_DIR="/root/.openclaw/workspace/dv_skills/references"
SCORE=100
ERRORS=()

# 定义主题和关键词
declare -A topics=(
    ["UVM"]="factory|phase|objection|sequence|config_db"
    ["SystemVerilog"]="rand|constraint|interface|class"
    ["Coverage"]="covergroup|coverpoint|cross"
    ["AMBA"]="AXI|AHB|APB"
    ["Register"]="ral|register model"
    ["Boundary"]="boundary"
)

total_topics=${#topics[@]}
covered=0

echo "=== Test 4: Content Coverage ==="
echo "Checking ${total_topics} topic categories..."
echo ""

for topic in "${!topics[@]}"; do
    keyword="${topics[$topic]}"
    files_with_keyword=$(grep -rlE "$keyword" "$REF_DIR"/*.md 2>/dev/null | wc -l)
    if [[ $files_with_keyword -gt 0 ]]; then
        echo "[PASS] $topic (found in $files_with_keyword file(s))"
        covered=$((covered + 1))
    else
        echo "[FAIL] $topic (keyword: $keyword)"
        ERRORS+=("Topic not covered: $topic")
        SCORE=$((SCORE - 15))
    fi
done

echo ""
echo "Topics covered: $covered/${total_topics}"

# 确保分数不低于0
[[ $SCORE -lt 0 ]] && SCORE=0

echo "SCORE: $SCORE/100"
if [[ ${#ERRORS[@]} -gt 0 ]]; then
    echo "ERRORS:"
    for e in "${ERRORS[@]}"; do
        echo "  - $e"
    done
fi

exit 0