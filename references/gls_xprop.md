# 门级仿真（GLS）、SDF 与时序/X 传播验证

> 适用范围：综合后网表仿真（gate-level simulation）、SDF 时序标注、X 传播检查
> 约定：命令示例以 VCS / Questa 为主，库与网表来自同一次综合

## 目录

1. [为什么做门级仿真](#1-为什么做门级仿真)
2. [输入与版本管理](#2-输入与版本管理)
3. [编译与 SDF 标注](#3-编译与-sdf-标注)
4. [时序检查与违例处理](#4-时序检查与违例处理)
5. [X 传播与 X 语义](#5-x-传播与-x-语义)
6. [测试集策略](#6-测试集策略)
7. [常见差异与排查](#7-常见差异与排查)
8. [常见错误写法](#8-常见错误写法)
9. [检查清单](#9-检查清单)

---

## 1. 为什么做门级仿真

RTL 通过并不代表网表通过。门级与 RTL 的差异来自五处：

| 差异来源 | 典型表现 |
|---------|---------|
| 时序（SDF） | 建立/保持违例、亚稳态、异步复位恢复时间不足 |
| 复位与初始化 | RTL 中 `initial` 赋值的寄存器在门级没有初值，变成 X |
| 综合优化 | 冗余逻辑被删、信号被改名、层次被展平，断言/force 失效 |
| DFT 插入 | 扫描链、测试时钟、`scan_en` 改变上电行为 |
| 时钟与低功耗结构 | 时钟门控单元、隔离单元、电源开关引入新路径 |

GLS 的定位：

- **不是**用来替代全量 RTL 回归（太慢），而是作为 sign-off 前的最后一道结构检查
- 主要目标：复位与初始化、时序相关功能、低功耗/隔离、DFT 旁路后可工作
- 输出可信度取决于 SDF 是否真正标注成功、corner 是否选对、测试集是否覆盖关键路径

---

## 2. 输入与版本管理

| 输入 | 说明 | 版本要求 |
|------|------|---------|
| 网表 | `.v` 或压缩 `.vg`，来自综合 | 与 SDF 同一综合批次 |
| SDF | min / typ / max 三个 corner | 同上 |
| 工艺库仿真模型 | `.v` 行为模型 + `-y` 库目录 + `+libext+.v` | 与综合用 `.db` 同版本 |
| 存储器模型 | SRAM/ROM 厂商仿真模型（通常单独提供） | 与实例化宏一致 |
| UPF | 低功耗相关（可选） | 与网表同版本 |

版本管理要求：

- 记录综合脚本 hash、网表与 SDF 的生成时间、库版本号，写进仿真日志首行
- 网表与 SDF 不同批次会出现"时序与结构不匹配"，这类失败最难查
- 存储器模型缺失时通常会得到空壳（读全 X），不要误判为 DUT bug

---

## 3. 编译与 SDF 标注

### 3.1 编译命令

```bash
vcs -full64 -sverilog -timescale=1ns/1ps \
    +neg_tchk +sdfverbose \
    -debug_access+all -kdb \
    -y ${LIB_DIR} +libext+.v \
    -f gls_filelist.f \
    -top tb_top \
    -l gls_compile.log
```

关键选项：

- `+neg_tchk`：允许负时序检查值，否则部分 SDF 数据被丢弃
- `+sdfverbose`：打印标注细节，便于确认是否标注成功
- `-debug_access+all -kdb`：保留信号可见性，供波形与断言调试
- `-timescale`：必须与 TB、库、SDF 单位一致（常见 `1ns/1ps`）

Questa 侧对应写法：

```bash
vlog -sv +incdir+${RTL_DIR} -y ${LIB_DIR} +libext+.v \
     -f gls_filelist.f
vsim -c -t 1ps -sdf max /tb_top/dut=netlist_max.sdf \
     tb_top -do "run -all; quit -f"
```

### 3.2 SDF 标注

```systemverilog
initial begin
    // 第三个参数是 SDF 日志，第五个参数指定 corner
    $sdf_annotate("netlist_max.sdf", tb_top.dut, "sdf_annotate.log", , "MAXIMUM");
end
```

标注必须自检，不能"标了就算"：

```systemverilog
initial begin
    $sdf_annotate("netlist_max.sdf", tb_top.dut, "sdf_annotate.log");
    #1;
    if ($test$plusargs("CHECK_SDF")) begin
        // 人工确认 sdf_annotate.log 中出现 "annotation completed" 与标注条数
        $display("[GLS] 请检查 sdf_annotate.log：标注路径数、失败数、corner");
    end
end
```

判定标准：

- 日志里出现标注完成，且失败数（failed）为 0 或已逐条确认为可忽略
- 顶层层次路径与网表一致（综合后常被展平，`tb_top.dut.u_core` 可能不存在）
- 标注的 corner 与本次验证目标一致

---

## 4. 时序检查与违例处理

### 4.1 corner 选择

| 检查类型 | 使用的 corner | 说明 |
|---------|--------------|------|
| 建立时间（setup） | max | 延迟最大、最晚到达 |
| 保持时间（hold） | min | 延迟最小、最早到达 |
| 恢复/移除（recovery/removal） | 通常 max | 异步复位相关 |

**一次仿真只能验一个 corner**。用 max 跑 hold 会得到大量假违例，反之亦然。

### 4.2 违例的处理原则

- 默认 timing violation 只是 warning，必须靠日志 grep 统计并纳入判定
- 不允许用 `+notimingchecks` 全局关闭来"让仿真通过"
- 异步跨时钟路径的违例，需要 STA 确认是 false path 后，才可在 TB 侧用工具选项按实例屏蔽
- 复位恢复/移除违例优先排查复位释放时机（与 `riscv_verification.md` 的复位握手机制相关）

判定脚本片段：

```bash
# 统计时序违例，非零即判失败
VIOL=$(grep -ciE 'timing violation|setup violation|hold violation' gls.log)
if [ "${VIOL}" -ne 0 ]; then
    echo "FAIL: GLS 出现 ${VIOL} 条时序违例"
    grep -inE 'timing violation|setup violation|hold violation' gls.log | head -5
    exit 1
fi
```

---

## 5. X 传播与 X 语义

### 5.1 为什么门级更容易暴露 X

| 场景 | RTL 行为 | 门级行为 |
|------|---------|---------|
| 未复位寄存器 | `initial` 赋初值，或仿真器默认 0 | 无初值，保持 X |
| `if (x)` 分支 | 多数仿真器按 0 分支走（X 乐观） | 门级单元输出 X，传播更远 |
| 三态总线 | 可能有默认驱动 | 无驱动即 X |
| 存储器未初始化 | 部分模型自动清零 | 读未写地址返回 X |

### 5.2 打开 X 悲观语义

- VCS：`-xprop=tmerge`（默认）或 `-xprop=xmerge`，后者更严格
- Questa：使用其 X 处理选项（按版本查 `vopt` 帮助），或直接跑门级
- 原则：**X 悲观模式用来找问题，不用来日常回归**（会引入大量已知噪声）

### 5.3 复位后 X 检查

```systemverilog
module x_monitor #(
    parameter int W = 32,
    parameter string NAME = "sig"
) (
    input logic          clk,
    input logic          rst_n,
    input logic [W-1:0]  sig
);
    always_ff @(posedge clk) begin
        if (rst_n && $isunknown(sig))
            $error("[GLS-X] %s 在复位释放后出现 X", NAME);
    end
endmodule
```

检查范围建议：所有功能寄存器输出、状态机状态、总线有效/就绪信号、存储器读数据。

### 5.4 比对代码必须用 `!==`

```systemverilog
// 错误：X 与 0 比较结果为 X，if 不成立，漏报
if (act_data != exp_data) `uvm_error("GLS", "mismatch")

// 正确：显式处理 X
if (act_data !== exp_data) `uvm_error("GLS", $sformatf("exp=0x%0h act=0x%0h", exp_data, act_data))
```

这是 GLS 中最容易造成"假通过"的写法：门级输出变 X 后，用 `!=` 比对的 scoreboard 不会报错。

---

## 6. 测试集策略

门级仿真慢一到两个数量级，测试集必须精选：

| 优先级 | 用例 | 目的 |
|--------|------|------|
| 1 | 复位 + 启动冒烟 | 验证复位、初始化、时钟门控 |
| 2 | 关键数据路径定向用例 | 验证时序最紧的路径 |
| 3 | 低功耗场景（隔离/保留/电源开关） | 验证 UPF 结构 |
| 4 | DFT 旁路后可工作 | 验证扫描插入未破坏功能 |
| 5 | 关键错误/中断路径 | 验证异常处理在门级仍成立 |
| 6 | 少量随机种子（非全量） | 兜底 |

工程处理：

- 用 `` `ifdef GLS `` 屏蔽不可综合或不适用代码（`initial`、`force`、DPI 打印、部分 SVA）
- 层次路径统一走 `uvm_config_db` 或宏定义，避免门级展平后编译失败
- 门级覆盖率通常只收集 toggle 与功能覆盖，代码覆盖率以 RTL 为准

---

## 7. 常见差异与排查

RTL 通过、门级失败时，按此顺序排查：

1. **SDF 是否真的标注成功**：看 `sdf_annotate.log` 的失败数与路径
2. **corner 是否选对**：setup 用 max、hold 用 min
3. **是否有 X**：先跑 X 悲观模式，看第一个 X 出现的信号
4. **复位是否完整**：门级没有 `initial` 初值，未复位寄存器会一直是 X
5. **层次名是否失效**：force/probe 的路径在展平后找不到
6. **存储器模型是否接上**：读数据全 X 常见于此
7. **时钟门控/隔离单元是否被正确使能**：低功耗结构需要 TB 驱动控制信号

| 现象 | 常见根因 |
|------|---------|
| 上电后所有信号 X | 复位未释放、时钟未起、SDF 标注失败 |
| 某模块输出恒 X | 该模块未复位，或存储器模型缺失 |
| 功能偶发错误 | 建立/保持违例、亚稳态传播 |
| 比 RTL 慢很多但功能对 | SDF 延迟生效（正常），确认未超时即可 |
| 断言大量失败但 RTL 正常 | 门级层次改动导致采样信号错误 |
| 复位后短暂错误 | 复位恢复/移除时间违例 |

---

## 8. 常见错误写法

| 写法 | 问题 | 正确做法 |
|------|------|---------|
| 全局 `+notimingchecks` | 时序违例被隐藏，GLS 失去意义 | 只对已确认的 false path 按实例屏蔽 |
| 不检查 SDF 标注结果 | 实际未标注，等于用零延时跑网表 | 检查日志失败数与路径数 |
| 用 max corner 验 hold | 大量假违例 | setup/hold 分开跑 |
| scoreboard 用 `!=` 比对 | X 变"通过" | 用 `!==` |
| 直接 force 网表内部信号 | 优化后路径不存在，或强行改变功能 | 通过正式接口或 DFT 旁路控制 |
| 沿用 RTL 层次路径 | 门级展平后编译/运行失败 | 用 config_db 或宏注入路径 |
| 门级跑全量随机回归 | 时间不可接受，收益低 | 精选定向用例 |
| 只看 `$finish` 判定通过 | 超时/挂死也算结束 | 检查 UVM_ERROR 与 done 信号 |

---

## 9. 检查清单

**输入**

- [ ] 网表与 SDF 来自同一综合批次，版本号已记录
- [ ] 工艺库仿真模型与综合 `.db` 同版本
- [ ] 存储器模型已接入，读未写地址行为明确
- [ ] timescale 在 TB、库、SDF 间一致

**标注**

- [ ] `$sdf_annotate` 执行成功，失败数为 0 或已确认
- [ ] 标注 corner 与验证目标匹配
- [ ] 顶层层次路径在网表中存在

**时序**

- [ ] setup 用 max、hold 用 min，分两次仿真
- [ ] 时序违例有统计脚本并纳入通过判定
- [ ] 屏蔽的违例有 STA 确认依据

**X 传播**

- [ ] 所有功能寄存器复位后不再是 X
- [ ] 状态机、valid/ready、存储器读数据纳入 X 检查
- [ ] 比对代码使用 `!==`
- [ ] X 悲观模式至少跑过一轮并确认无非预期 X

**测试集**

- [ ] 冒烟、关键路径、低功耗、DFT 旁路用例已纳入
- [ ] `ifdef GLS` 屏蔽项已评审
- [ ] 门级通过判定同时检查 UVM_ERROR 与固件 done 信号
