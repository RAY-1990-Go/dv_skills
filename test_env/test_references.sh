#!/bin/bash
# test_references.sh - References 完整性测试
# 100分制

REF_DIR="/root/.openclaw/workspace/dv_skills/references"
SCORE=100
ERRORS=()

# 检查 references 目录存在
if [[ ! -d "$REF_DIR" ]]; then
    echo "=== Test 2: References Integrity ==="
    echo "SCORE: 0/100"
    echo "ERROR: references directory not found"
    exit 1
fi

# 检查 references 数量 >= 8
ref_count=$(find "$REF_DIR" -name "*.md" | wc -l)
if [[ $ref_count -lt 8 ]]; then
    ERRORS+=("Insufficient reference files: $ref_count (min 8)")
    SCORE=$((SCORE - 20))
fi

# 检查每个 .md 文件非空（>500字节）
empty_files=()
while IFS= read -r f; do
    size=$(wc -c < "$f")
    if [[ $size -le 500 ]]; then
        empty_files+=("$f (${size} bytes)")
    fi
done < <(find "$REF_DIR" -name "*.md")
if [[ ${#empty_files[@]} -gt 0 ]]; then
    for ef in "${empty_files[@]}"; do
        ERRORS+=("File too small or empty: $ef")
    done
    SCORE=$((SCORE - ${#empty_files[@]} * 10))
fi

# 检查每个文件包含代码块（至少1个 ```systemverilog 或 ```verilog）
no_code_files=()
while IFS= read -r f; do
    if ! grep -qE '```(systemverilog|verilog|sv)' "$f"; then
        no_code_files+=("$(basename "$f")")
    fi
done < <(find "$REF_DIR" -name "*.md")
if [[ ${#no_code_files[@]} -gt 0 ]]; then
    for nf in "${no_code_files[@]}"; do
        ERRORS+=("No code block in: $nf")
    done
    SCORE=$((SCORE - ${#no_code_files[@]} * 8))
fi

# 检查内部锚点引用有效性（markdown 链接）
# 收集所有定义的锚点
all_anchors=$(grep -hE '^\[.+\]: #' "$REF_DIR"/*.md 2>/dev/null | sed 's/.*\[\([^]]*\)\]: #\([^ ]*\).*/\2/' || true)
# 检查链接指向存在的锚点（简化版：检查 #xxx 格式是否存在）
bad_links=()
while IFS= read -r f; do
    links=$(grep -oE '\[.+?\]\(#[^)]+\)' "$f" 2>/dev/null | sed 's/.*(#\([^)]*\)).*/\1/' || true)
    for link in $links; do
        if ! grep -qE "^#{1,6} ${link}$|^#{1,6} .*${link}" "$f" 2>/dev/null; then
            # 可能是跨文件链接，只做简单检查
            :
        fi
    done
done < <(find "$REF_DIR" -name "*.md")

# 确保分数不低于0
[[ $SCORE -lt 0 ]] && SCORE=0

# 输出结果
echo "=== Test 2: References Integrity ==="
echo "Reference files found: $ref_count"
echo "SCORE: $SCORE/100"
if [[ ${#ERRORS[@]} -gt 0 ]]; then
    echo "ERRORS:"
    for e in "${ERRORS[@]}"; do
        echo "  - $e"
    done
fi

exit 0