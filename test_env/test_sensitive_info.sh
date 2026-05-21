#!/bin/bash
# test_sensitive_info.sh - 敏感信息扫描
# 100分制

REF_DIR="/root/.openclaw/workspace/dv_skills/references"
SKILL_FILE="/root/.openclaw/workspace/dv_skills/SKILL.md"
SCORE=100
ERRORS=()

# 敏感词列表（真正的敏感内容）
sensitive_patterns=(
    "芯片验证日记"
    "IMA知识库"
    "授权"
    "版权所有"
)

# 检查 SKILL.md
for pattern in "${sensitive_patterns[@]}"; do
    result=$(grep -nE "$pattern" "$SKILL_FILE" 2>/dev/null || true)
    if [[ -n "$result" ]]; then
        ERRORS+=("SKILL.md contains sensitive pattern '$pattern': $result")
        SCORE=$((SCORE - 15))
    fi
done

# 检查 "来源：" 开头行（非 blockquote）
result=$(grep -nE "^来源：" "$SKILL_FILE" 2>/dev/null || true)
if [[ -n "$result" ]]; then
    ERRORS+=("SKILL.md contains '来源：' attribution: $result")
    SCORE=$((SCORE - 15))
fi

# 检查 "参考：" 开头行（非 blockquote）
result=$(grep -nE "^参考：" "$SKILL_FILE" 2>/dev/null || true)
if [[ -n "$result" ]]; then
    ERRORS+=("SKILL.md contains '参考：' reference: $result")
    SCORE=$((SCORE - 15))
fi

# 检查所有 references 文件
# 排除 blockquote (> 开头) 的提取标注行（这些是公开文档属性，不是隐私泄露）
while IFS= read -r f; do
    fname=$(basename "$f")
    for pattern in "${sensitive_patterns[@]}"; do
        result=$(grep -nE "$pattern" "$f" 2>/dev/null || true)
        if [[ -n "$result" ]]; then
            ERRORS+=("$fname: contains '$pattern': $(echo "$result" | head -1)")
            SCORE=$((SCORE - 5))
        fi
    done
    
    # 检查 "来源：" 开头行（非 blockquote）
    result=$(grep -nE "^来源：" "$f" 2>/dev/null || true)
    if [[ -n "$result" ]]; then
        ERRORS+=("$fname: contains '来源：' marker: $(echo "$result" | head -1)")
        SCORE=$((SCORE - 5))
    fi
    
    # 检查 "参考：" 开头行（非 blockquote）
    result=$(grep -nE "^参考：" "$f" 2>/dev/null || true)
    if [[ -n "$result" ]]; then
        ERRORS+=("$fname: contains '参考：' marker: $(echo "$result" | head -1)")
        SCORE=$((SCORE - 5))
    fi
done < <(find "$REF_DIR" -name "*.md")

# 确保分数不低于0
[[ $SCORE -lt 0 ]] && SCORE=0

# 输出结果
echo "=== Test 6: Sensitive Information Scan ==="
echo "SCORE: $SCORE/100"
if [[ ${#ERRORS[@]} -gt 0 ]]; then
    echo "ERRORS:"
    for e in "${ERRORS[@]}"; do
        echo "  - $e"
    done
fi

exit 0