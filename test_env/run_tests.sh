#!/bin/bash
# run_tests.sh - 主测试脚本
# 执行所有测试并计算加权总分

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
REPORT_DIR="$SCRIPT_DIR/reports"

mkdir -p "$REPORT_DIR"

echo "========================================"
echo "  DV Skills Test Framework"
echo "  Project: $PROJECT_DIR"
echo "========================================"
echo ""

# 各个测试的权重
WEIGHT_SKILL_FORMAT=15
WEIGHT_REFS=10
WEIGHT_CODE=25
WEIGHT_COVERAGE=40
WEIGHT_TRIGGER=5
WEIGHT_SENSITIVE=5

TOTAL_WEIGHT=$((WEIGHT_SKILL_FORMAT + WEIGHT_REFS + WEIGHT_CODE + WEIGHT_COVERAGE + WEIGHT_TRIGGER + WEIGHT_SENSITIVE))

# 临时分数文件
SCORE_SKILL_FORMAT=$(mktemp)
SCORE_REFS=$(mktemp)
SCORE_CODE=$(mktemp)
SCORE_COVERAGE=$(mktemp)
SCORE_TRIGGER=$(mktemp)
SCORE_SENSITIVE=$(mktemp)

# 执行测试1: SKILL.md 格式
echo "[1/6] Running SKILL.md format test..."
if bash "$SCRIPT_DIR/test_skill_format.sh" 2>&1 | tee "$REPORT_DIR/test_skill_format.log"; then
    score=$(grep "^SCORE:" "$REPORT_DIR/test_skill_format.log" | awk '{print $2}' | awk -F'/' '{print $1}')
    echo "$score" > "$SCORE_SKILL_FORMAT"
fi
echo ""

# 执行测试2: References 完整性
echo "[2/6] Running references integrity test..."
if bash "$SCRIPT_DIR/test_references.sh" 2>&1 | tee "$REPORT_DIR/test_references.log"; then
    score=$(grep "^SCORE:" "$REPORT_DIR/test_references.log" | awk '{print $2}' | awk -F'/' '{print $1}')
    echo "$score" > "$SCORE_REFS"
fi
echo ""

# 执行测试3: 代码示例有效性
echo "[3/6] Running code examples test..."
if bash "$SCRIPT_DIR/test_code_examples.sh" 2>&1 | tee "$REPORT_DIR/test_code_examples.log"; then
    score=$(grep "^SCORE:" "$REPORT_DIR/test_code_examples.log" | awk '{print $2}' | awk -F'/' '{print $1}')
    echo "$score" > "$SCORE_CODE"
fi
echo ""

# 执行测试4: 内容覆盖率
echo "[4/6] Running content coverage test..."
if bash "$SCRIPT_DIR/test_coverage.sh" 2>&1 | tee "$REPORT_DIR/test_coverage.log"; then
    score=$(grep "^SCORE:" "$REPORT_DIR/test_coverage.log" | awk '{print $2}' | awk -F'/' '{print $1}')
    echo "$score" > "$SCORE_COVERAGE"
fi
echo ""

# 执行测试5: 技能触发条件
echo "[5/6] Running trigger conditions test..."
if bash "$SCRIPT_DIR/test_trigger.sh" 2>&1 | tee "$REPORT_DIR/test_trigger.log"; then
    score=$(grep "^SCORE:" "$REPORT_DIR/test_trigger.log" | awk '{print $2}' | awk -F'/' '{print $1}')
    echo "$score" > "$SCORE_TRIGGER"
fi
echo ""

# 执行测试6: 敏感信息扫描
echo "[6/6] Running sensitive info scan..."
if bash "$SCRIPT_DIR/test_sensitive_info.sh" 2>&1 | tee "$REPORT_DIR/test_sensitive_info.log"; then
    score=$(grep "^SCORE:" "$REPORT_DIR/test_sensitive_info.log" | awk '{print $2}' | awk -F'/' '{print $1}')
    echo "$score" > "$SCORE_SENSITIVE"
fi
echo ""

# 读取分数（默认值0）
read s1 < "$SCORE_SKILL_FORMAT" 2>/dev/null || s1=0
read s2 < "$SCORE_REFS" 2>/dev/null || s2=0
read s3 < "$SCORE_CODE" 2>/dev/null || s3=0
read s4 < "$SCORE_COVERAGE" 2>/dev/null || s4=0
read s5 < "$SCORE_TRIGGER" 2>/dev/null || s5=0
read s6 < "$SCORE_SENSITIVE" 2>/dev/null || s6=0

# 计算加权总分
total_score=$(echo "scale=2; ($s1*$WEIGHT_SKILL_FORMAT + $s2*$WEIGHT_REFS + $s3*$WEIGHT_CODE + $s4*$WEIGHT_COVERAGE + $s5*$WEIGHT_TRIGGER + $s6*$WEIGHT_SENSITIVE) / $TOTAL_WEIGHT" | bc)

echo "========================================"
echo "  TEST RESULTS SUMMARY"
echo "========================================"
printf "%-30s %6s %6s\n" "Test" "Score" "Weight"
printf "%-30s %6s %6s\n" "Test 1: SKILL.md Format" "$s1/100" "${WEIGHT_SKILL_FORMAT}%"
printf "%-30s %6s %6s\n" "Test 2: References Integrity" "$s2/100" "${WEIGHT_REFS}%"
printf "%-30s %6s %6s\n" "Test 3: Code Examples" "$s3/100" "${WEIGHT_CODE}%"
printf "%-30s %6s %6s\n" "Test 4: Content Coverage" "$s4/100" "${WEIGHT_COVERAGE}%"
printf "%-30s %6s %6s\n" "Test 5: Trigger Conditions" "$s5/100" "${WEIGHT_TRIGGER}%"
printf "%-30s %6s %6s\n" "Test 6: Sensitive Info Scan" "$s6/100" "${WEIGHT_SENSITIVE}%"
echo "----------------------------------------"
printf "%-30s %6s\n" "WEIGHTED TOTAL" "$total_score/100"
echo "========================================"

# 生成报告
cat > "$REPORT_DIR/final_report.md" << REPORT_EOF
# DV Skills Test Report

**Generated:** $(date '+%Y-%m-%d %H:%M:%S')
**Project:** dv_skills
**Delivery Threshold:** 75/100

## Scores

| Test | Score | Weight | Weighted |
|------|-------|--------|----------|
| Test 1: SKILL.md Format | $s1/100 | ${WEIGHT_SKILL_FORMAT}% | $(echo "scale=2; $s1*$WEIGHT_SKILL_FORMAT/100" | bc)/${WEIGHT_SKILL_FORMAT}% |
| Test 2: References Integrity | $s2/100 | ${WEIGHT_REFS}% | $(echo "scale=2; $s2*$WEIGHT_REFS/100" | bc)/${WEIGHT_REFS}% |
| Test 3: Code Examples | $s3/100 | ${WEIGHT_CODE}% | $(echo "scale=2; $s3*$WEIGHT_CODE/100" | bc)/${WEIGHT_CODE}% |
| Test 4: Content Coverage | $s4/100 | ${WEIGHT_COVERAGE}% | $(echo "scale=2; $s4*$WEIGHT_COVERAGE/100" | bc)/${WEIGHT_COVERAGE}% |
| Test 5: Trigger Conditions | $s5/100 | ${WEIGHT_TRIGGER}% | $(echo "scale=2; $s5*$WEIGHT_TRIGGER/100" | bc)/${WEIGHT_TRIGGER}% |
| Test 6: Sensitive Info Scan | $s6/100 | ${WEIGHT_SENSITIVE}% | $(echo "scale=2; $s6*$WEIGHT_SENSITIVE/100" | bc)/${WEIGHT_SENSITIVE}% |
| **TOTAL** | | 100% | **$total_score/100** |

## Result

**$( [[ $(echo "$total_score >= 75" | bc) -eq 1 ]] && echo "✅ PASS - Ready for delivery" || echo "❌ FAIL - Needs improvement" )**

## Detailed Logs

- \`reports/test_skill_format.log\` - SKILL.md format test
- \`reports/test_references.log\` - References integrity test
- \`reports/test_code_examples.log\` - Code examples test
- \`reports/test_coverage.log\` - Content coverage test
- \`reports/test_trigger.log\` - Trigger conditions test
- \`reports/test_sensitive_info.log\` - Sensitive information scan
REPORT_EOF

echo ""
echo "Report written to: $REPORT_DIR/final_report.md"

# 清理临时文件
rm -f "$SCORE_SKILL_FORMAT" "$SCORE_REFS" "$SCORE_CODE" "$SCORE_COVERAGE" "$SCORE_TRIGGER" "$SCORE_SENSITIVE"

# 返回退出码
if [[ $(echo "$total_score >= 75" | bc) -eq 1 ]]; then
    echo ""
    echo "✅ PASS - Total score $total_score >= 75"
    exit 0
else
    echo ""
    echo "❌ FAIL - Total score $total_score < 75"
    exit 1
fi