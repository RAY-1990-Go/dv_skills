#!/bin/bash
# test_skill_format.sh - SKILL.md 格式测试
# 100分制

SKILL_FILE="/root/.openclaw/workspace/dv_skills/SKILL.md"
SCORE=100
ERRORS=()

# 检查文件存在
if [[ ! -f "$SKILL_FILE" ]]; then
    echo "=== Test 1: SKILL.md Format ==="
    echo "SCORE: 0/100"
    echo "ERROR: SKILL.md not found"
    exit 1
fi

# 检查 YAML front matter 存在（第一行是 ---）
if ! head -1 "$SKILL_FILE" | grep -q "^---"; then
    ERRORS+=("Missing YAML front matter start '---'")
    SCORE=$((SCORE - 20))
fi

# 检查 --- 分隔符数量 >= 2
dash_count=$(grep -c "^---" "$SKILL_FILE" || true)
if [[ $dash_count -lt 2 ]]; then
    ERRORS+=("Not enough '---' separators (found $dash_count, need >= 2)")
    SCORE=$((SCORE - 10))
fi

# 提取 front matter 内容（第一个 --- 到第二个 --- 之间的内容）
# 使用更可靠的 awk 方式
front_matter=$(awk '
    BEGIN { in_fm=0; first=1 }
    /^---$/ {
        if (first) { in_fm=1; first=0; next }
        else { exit }
    }
    in_fm { print }
' "$SKILL_FILE")

if [[ -z "$front_matter" ]]; then
    ERRORS+=("Empty or missing front matter content")
    SCORE=$((SCORE - 20))
else
    # 检查必需字段
    if ! echo "$front_matter" | grep -q "^name:"; then
        ERRORS+=("Missing 'name' field in front matter")
        SCORE=$((SCORE - 15))
    fi
    
    if ! echo "$front_matter" | grep -q "^description:"; then
        ERRORS+=("Missing 'description' field in front matter")
        SCORE=$((SCORE - 15))
    fi
    
    if ! echo "$front_matter" | grep -q "^version"; then
        ERRORS+=("Missing 'version' field in front matter")
        SCORE=$((SCORE - 10))
    fi
    
    # 检查 description 长度（提取从 "description:" 到下一个顶层字段之间的内容）
    desc=$(echo "$front_matter" | awk '
        /^description:/ { in_desc=1; next }
        in_desc && /^[^[:space:]]/ { in_desc=0 }
        in_desc { print }
    ' | tr -d '\n\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    
    # 处理 multiline YAML (description: | 或 description: >)
    if echo "$front_matter" | grep -q "^description: |"; then
        desc=$(echo "$front_matter" | awk '
            /^description:/ { in_desc=1; getline; next }
            in_desc && /^[[:space:]]/ { print }
            in_desc && /^[^[:space:]]/ { in_desc=0 }
        ' | tr -d '\n\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    fi
    
    desc_len=${#desc}
    if [[ $desc_len -lt 20 ]]; then
        ERRORS+=("description too short: ${desc_len} chars (min 20)")
        SCORE=$((SCORE - 10))
    fi
    if [[ $desc_len -gt 500 ]]; then
        ERRORS+=("description too long: ${desc_len} chars (max 500)")
        SCORE=$((SCORE - 5))
    fi
fi

# 确保分数不低于0
[[ $SCORE -lt 0 ]] && SCORE=0

# 输出结果
echo "=== Test 1: SKILL.md Format ==="
echo "SCORE: $SCORE/100"
if [[ ${#ERRORS[@]} -gt 0 ]]; then
    echo "ERRORS:"
    for e in "${ERRORS[@]}"; do
        echo "  - $e"
    done
fi

exit 0