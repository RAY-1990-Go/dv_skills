#!/usr/bin/env bash
# run_tests.sh - 依次执行全部测试；任一项失败即返回非零
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
REPORT_DIR="$SCRIPT_DIR/reports"
mkdir -p "$REPORT_DIR"

SUITES=(
    "test_skill_format.sh|SKILL.md 格式与索引"
    "test_references.sh|references 完整性与断言配对"
    "test_code_examples.sh|代码示例结构与错误模式"
    "test_coverage.sh|主题覆盖"
    "test_trigger.sh|触发条件"
    "test_sensitive_info.sh|敏感信息与路径"
    "test_package.sh|打包一致性"
)

echo "========================================"
echo "  DV Skills Test Framework"
echo "  Project: $ROOT_DIR"
echo "========================================"

FAILED_SUITES=()
TOTAL_PASS=0
TOTAL_FAIL=0
SUMMARY=""

idx=0
for row in "${SUITES[@]}"; do
    idx=$((idx + 1))
    IFS='|' read -r script name <<< "$row"
    log="$REPORT_DIR/${script%.sh}.log"
    echo ""
    echo "[$idx/${#SUITES[@]}] $name"
    echo "----------------------------------------"
    bash "$SCRIPT_DIR/$script" 2>&1 | tee "$log"
    rc=${PIPESTATUS[0]}

    line=$(grep -E '^RESULT: ' "$log" | tail -1)
    p=$(echo "$line" | sed -n 's/.*pass=\([0-9]*\).*/\1/p')
    f=$(echo "$line" | sed -n 's/.*fail=\([0-9]*\).*/\1/p')
    [ -n "$p" ] || p=0
    [ -n "$f" ] || f=0
    TOTAL_PASS=$((TOTAL_PASS + p))
    TOTAL_FAIL=$((TOTAL_FAIL + f))

    if [ "$rc" -eq 0 ]; then
        status="PASS"
    else
        status="FAIL"
        FAILED_SUITES+=("$name")
    fi
    SUMMARY="$SUMMARY| $name | $p | $f | $status |\n"
done

TOTAL=$((TOTAL_PASS + TOTAL_FAIL))
SCORE=0
[ "$TOTAL" -gt 0 ] && SCORE=$((TOTAL_PASS * 100 / TOTAL))

echo ""
echo "========================================"
echo "  SUMMARY"
echo "========================================"
printf "%-34s %6s %6s %6s\n" "Suite" "Pass" "Fail" "Status"
echo "--------------------------------------------------------------------"
echo -e "$SUMMARY" | while IFS='|' read -r _ n p f st; do
    [ -n "${n// /}" ] || continue
    printf "%-34s %6s %6s %6s\n" "$n" "$p" "$f" "$st"
done
echo "--------------------------------------------------------------------"
printf "%-34s %6d %6d\n" "TOTAL" "$TOTAL_PASS" "$TOTAL_FAIL"
echo "SCORE: $SCORE/100 (通过率，不再使用加权/交付线)"
echo "========================================"

{
    echo "# DV Skills Test Report"
    echo ""
    echo "**Generated:** $(date '+%Y-%m-%d %H:%M:%S')"
    echo "**Project:** dv_skills"
    echo "**Policy:** 全部检查项必须通过；任一项失败即 FAIL（无加权分、无交付线）"
    echo ""
    echo "| Suite | Pass | Fail | Status |"
    echo "|-------|------|------|--------|"
    echo -e "$SUMMARY" | while IFS='|' read -r _ n p f st; do
        [ -n "${n// /}" ] || continue
        echo "| $n | $p | $f | $st |"
    done
    echo "| **TOTAL** | **$TOTAL_PASS** | **$TOTAL_FAIL** | **$([ ${#FAILED_SUITES[@]} -eq 0 ] && echo PASS || echo FAIL)** |"
    echo ""
    echo "## Logs"
    echo ""
    for row in "${SUITES[@]}"; do
        IFS='|' read -r script _ <<< "$row"
        echo "- \`reports/${script%.sh}.log\`"
    done
} > "$REPORT_DIR/final_report.md"

echo ""
echo "Report: $REPORT_DIR/final_report.md"

if [ ${#FAILED_SUITES[@]} -gt 0 ]; then
    echo ""
    echo "FAILED SUITES:"
    for s in "${FAILED_SUITES[@]}"; do echo "  - $s"; done
    exit 1
fi

echo ""
echo "ALL CHECKS PASSED"
exit 0
