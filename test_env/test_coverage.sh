#!/usr/bin/env bash
# test_coverage.sh - 主题覆盖检查（主题必须落在对应文档，且关键词齐全）
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
REF_DIR="$ROOT_DIR/references"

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

echo "=== Test 4: 主题覆盖 ==="

# 主题|文档|必须出现的关键词（逗号分隔）
TOPICS=(
    "UVM基础|uvm_verification.md|factory,phase,objection,sequence,config_db"
    "UVM进阶|uvm_advanced.md|phase,objection,config_db,factory"
    "SV约束|sv_constraints.md|constraint,dist,solve before,rand"
    "覆盖模型|coverage_model_design.md|covergroup,coverpoint,cross,bins"
    "覆盖率收敛|coverage_convergence.md|收敛,缺口,sign-off,覆盖"
    "RAL|ral_verification.md|uvm_reg,mirror,predict,access"
    "CDC|cdc_verification.md|亚稳态,异步FIFO,握手,同步器"
    "AMBA|amba_verification.md|APB,AHB,AXI,握手"
    "DDR|ddr_verification.md|ACT,PRE,REF,MRS"
    "低功耗|low_power_verification.md|UPF,isolation,retention,PSM"
    "EDA工具|eda_tool_guide.md|vcs,vlog,vsim,urg"
    "VIP|vip_usage.md|VIP,agent,scoreboard,BFM"
    "边界值|boundary_value_analysis.md|边界,min,max,边界值"
    "验证方法论|verification_methodology.md|ST,IT,BT,UT"
    "Scoreboard|scoreboard_refmodel.md|scoreboard,reference model,比对,DPI-C"
    "vplan与回归|vplan_regression.md|vplan,回归,覆盖率,seed"
    "PCIe|pcie_verification.md|PCIe,TLP,LTSSM,Completion"
    "RISC-V|riscv_verification.md|RISC-V,复位,镜像,ISA"
    "GLS与X传播|gls_xprop.md|SDF,门级,X 传播,时序"
    "形式验证|formal_verification.md|属性,等价性,形式,CDC"
    "SVA断言|sva_assertions.md|property,assert,implication,rose,past,bind"
    "中断与复位|interrupt_reset.md|中断,复位,优先级,使能,清除,同步"
    "外设接口|peripheral_interfaces.md|SPI,I2C,UART,GPIO,Timer,PWM"
    "SV基础设施|sv_tb_infrastructure.md|interface,clocking,virtual,mailbox,semaphore,enum"
    "存储|memory_storage.md|eMMC,SD,SRAM,Flash,ECC,FIFO"
    "DMA|dma_controller.md|DMA,描述符,一致性,对齐,cache,越界"
    "缓存一致性|cache_coherency.md|CHI,ACE,CCIX,一致性,snoop,coherent"
    "高速串行|highspeed_serial.md|Ethernet,USB,MIPI,SerDes,MAC,PCS"
)

BAD=""
for row in "${TOPICS[@]}"; do
    IFS='|' read -r name file kws <<< "$row"
    if [ ! -f "$REF_DIR/$file" ]; then
        BAD="$BAD ${name}(缺文件)"
        continue
    fi
    MISS=""
    IFS=',' read -ra arr <<< "$kws"
    for k in "${arr[@]}"; do
        grep -qi -- "$k" "$REF_DIR/$file" || MISS="$MISS $k"
    done
    [ -z "$MISS" ] || BAD="$BAD ${name}(缺:$MISS)"
done
[ -z "$BAD" ]; check "28 个主题均在对应文档中覆盖" $? "覆盖不足:$BAD"

# 每篇文档必须有目录或概述，便于渐进式检索
NO_NAV=""
for f in "$REF_DIR"/*.md; do
    [ -f "$f" ] || continue
    grep -qE '^(## 目录|## 概述|## 1\.|# )' "$f" || NO_NAV="$NO_NAV $(basename "$f")"
done
[ -z "$NO_NAV" ]; check "每篇文档有目录/概述结构" $? "缺少导航:$NO_NAV"

# 代码示例与检查清单的体量下限（避免只剩标题）
SHORT=""
for f in "$REF_DIR"/*.md; do
    [ -f "$f" ] || continue
    lines=$(wc -l < "$f" | tr -d ' ')
    [ "$lines" -ge 200 ] || SHORT="$SHORT $(basename "$f")(${lines}行)"
done
[ -z "$SHORT" ]; check "每篇文档 >= 200 行" $? "内容过薄:$SHORT"

finish
