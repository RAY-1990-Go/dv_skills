#!/bin/bash
# test_code_examples.sh - 代码示例有效性测试
# 100分制

REF_DIR="/root/.openclaw/workspace/dv_skills/references"
SCORE=100
WARNINGS=()
ERRORS=()

temp_file=$(mktemp)
trap "rm -f $temp_file" EXIT

# 提取所有 ```systemverilog 或 ```verilog 代码块内容
while IFS= read -r f; do
    awk '
        BEGIN { in_block=0 }
        $0 == "```systemverilog" || $0 == "```sv" || $0 == "```verilog" { in_block=1; next }
        in_block && $0 == "```" { in_block=0; next }
        in_block { print }
    ' "$f" >> "$temp_file"
done < <(find "$REF_DIR" -name "*.md")

if [[ ! -s "$temp_file" ]]; then
    echo "=== Test 3: Code Examples ==="
    echo "SCORE: 0/100"
    echo "ERROR: No SystemVerilog code blocks found"
    exit 1
fi

total_lines=$(wc -l < "$temp_file")
echo "Total code lines extracted: $total_lines"

# 排除注释行和表格行后统计
clean_file=$(mktemp)
grep -vE '^\s*//|^\s*\*|^\s*/\*|^\s*\*\s|^\|' "$temp_file" > "$clean_file" || true

# 检查 class/endclass 配对（只在非注释、非空行）
class_count=$(grep -cE '^[[:space:]]*class[[:space:]]+[a-zA-Z_]' "$clean_file" || true)
endclass_count=$(grep -cE '^[[:space:]]*endclass[[:space:]]*' "$clean_file" || true)
if [[ $class_count -ne $endclass_count ]]; then
    ERRORS+=("class/endclass mismatch: $class_count classes but $endclass_count endclass")
    SCORE=$((SCORE - 10))
fi

# 检查 module/endmodule 配对
module_count=$(grep -cE '^[[:space:]]*module[[:space:]]+[a-zA-Z_]' "$clean_file" || true)
endmodule_count=$(grep -cE '^[[:space:]]*endmodule[[:space:]]*' "$clean_file" || true)
if [[ $module_count -ne $endmodule_count ]]; then
    ERRORS+=("module/endmodule mismatch: $module_count modules but $endmodule_count endmodule")
    SCORE=$((SCORE - 10))
fi

# 检查 function/endfunction 配对
func_count=$(grep -cE '^[[:space:]]*function[[:space:]]+[a-zA-Z_]' "$clean_file" || true)
endfunc_count=$(grep -cE '^[[:space:]]*endfunction[[:space:]]*' "$clean_file" || true)
if [[ $func_count -ne $endfunc_count ]]; then
    diff=$((func_count - endfunc_count))
    abs_diff=${diff#-}
    if [[ $abs_diff -gt 10 ]]; then
        ERRORS+=("function/endfunction mismatch: $func_count functions but $endfunc_count endfunction")
        SCORE=$((SCORE - 5))
    fi
fi

# 检查 task/endtask 配对
task_count=$(grep -cE '^[[:space:]]*task[[:space:]]+[a-zA-Z_]' "$clean_file" || true)
endtask_count=$(grep -cE '^[[:space:]]*endtask[[:space:]]*' "$clean_file" || true)
if [[ $task_count -ne $endtask_count ]]; then
    diff=$((task_count - endtask_count))
    abs_diff=${diff#-}
    if [[ $abs_diff -gt 10 ]]; then
        ERRORS+=("task/endtask mismatch: $task_count tasks but $endtask_count endtask")
        SCORE=$((SCORE - 5))
    fi
fi

# 检查 UVM utils
uvm_comp_utils=$(grep -c 'uvm_component_utils' "$clean_file" || true)
uvm_obj_utils=$(grep -c 'uvm_object_utils' "$clean_file" || true)
if [[ $((uvm_comp_utils + uvm_obj_utils)) -eq 0 ]]; then
    WARNINGS+=("No UVM utils macros found")
fi

# 检查 begin/end 配对
begin_count=$(grep -cE '^[[:space:]]*begin' "$clean_file" || true)
end_count=$(grep -cE '^[[:space:]]*end' "$clean_file" || true)
if [[ $begin_count -gt 0 ]]; then
    diff=$((begin_count - end_count))
    abs_diff=${diff#-}
    if [[ $abs_diff -gt 10 ]]; then
        WARNINGS+=("begin/end potentially mismatched: ~$begin_count begin vs ~$end_count end")
    fi
fi

rm -f "$clean_file"

# 确保分数不低于0
[[ $SCORE -lt 0 ]] && SCORE=0

echo "=== Test 3: Code Examples ==="
echo "class/endclass: $class_count/$endclass_count"
echo "module/endmodule: $module_count/$endmodule_count"
echo "function/endfunction: $func_count/$endfunc_count"
echo "task/endtask: $task_count/$endtask_count"
echo "SCORE: $SCORE/100"
if [[ ${#ERRORS[@]} -gt 0 ]]; then
    echo "ERRORS:"
    for e in "${ERRORS[@]}"; do
        echo "  - $e"
    done
fi
if [[ ${#WARNINGS[@]} -gt 0 ]]; then
    echo "WARNINGS:"
    for w in "${WARNINGS[@]}"; do
        echo "  - $w"
    done
fi

exit 0