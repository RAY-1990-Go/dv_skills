# RISC-V CPU 验证指南

> 适用范围：RISC-V 核心在 SoC/子系统环境中的 bring-up 与功能验证
> 约定：ISA 参考 RV32I/RV64I 与特权架构 1.11+，示例基于 UVM 1.2 / IEEE 1800.2

## 目录

1. [适用范围与前提](#1-适用范围与前提)
2. [开源核选型](#2-开源核选型)
3. [最小可运行环境的组成](#3-最小可运行环境的组成)
4. [CPU 在仿真环境中如何跑起来](#4-cpu-在仿真环境中如何跑起来)
5. [镜像与工具链](#5-镜像与工具链)
6. [虚拟 CPU（ISS）后端](#6-虚拟-cpuiss后端)
7. [结束判定与调试](#7-结束判定与调试)
8. [验证点与断言](#8-验证点与断言)
9. [测试程序与覆盖率](#9-测试程序与覆盖率)
10. [常见挂死与错误写法](#10-常见挂死与错误写法)
11. [检查清单](#11-检查清单)

---

## 1. 适用范围与前提

### 1.1 覆盖范围

| 层次 | 内容 | 本指南 |
|------|------|--------|
| 核心微架构 | 流水线、乱序、分支预测 | 只讲验证切入点，不展开实现 |
| ISA 功能 | 指令语义、CSR、异常/中断 | 重点 |
| SoC 集成 | 取指/数据总线、中断、复位、启动 | 重点 |
| 软件栈 | 启动代码、链接脚本、结束判定 | 重点 |

### 1.2 前置假设

- 已有可编译的 RISC-V 工具链（`riscv32-unknown-elf-gcc` 或 `riscv64-unknown-elf-gcc`）
- 已明确 DUT 的 ISA 子集（是否有 C 扩展、F/D、MMU、PMP）
- 已明确复位向量地址与总线接口类型（AXI4 / TileLink / 私有 SRAM 接口）

> 核的 ISA 配置决定了验证点：有 C 扩展时取指只能 2 字节对齐；有 MMU 时必须验证地址翻译与 TLB；有 PMP 时越权访问要触发异常而不是挂死。

---

## 2. 开源核选型

用开源核做验证目标或对照模型时，按验证目的选型：

| 核 | ISA | 微架构概况 | 总线 | 适合的验证场景 | 许可证（以仓库为准） |
|----|-----|-----------|------|---------------|-------------------|
| PicoRV32 | RV32IMC | 多周期、无流水线 | 私有 memory 接口，可包 AXI4-Lite | 环境 bring-up、总线与外设连通性 | ISC |
| Ibex | RV32IMC | 2 级流水 | 类 SRAM 取指/数据口，可接 AXI | 低功耗 MCU、PMP/中断验证；带 RVFI 可做指令比对 | Apache-2.0 |
| VexRiscv | RV32/RV64 | 可配 2~5 级，可带 MMU | AXI4 / Wishbone | 配置化验证、带 cache/MMU 的子系统 | MIT |
| Rocket Chip | RV64GC | 5 级顺序单发射 | TileLink | 完整 SoC（BootROM + HTIF）、Linux 启动 | BSD-3 |
| BOOM | RV64GC | 乱序多发射 | TileLink | 性能与乱序正确性验证 | BSD-3 |
| CVA6（Ariane） | RV64GC | 6 级顺序，支持 MMU | AXI4 | 应用级核、Linux/MMU/中断验证 | SHL-0.51 |
| SweRV EH1/EH2 | RV32IMC | EH1 双发射、EH2 双线程 | AXI4 | MCU 级、多线程/低功耗 | Apache-2.0 |

选型建议：

- **只想把 SoC 环境跑通**：PicoRV32 最省事（无 cache、无 MMU、复位后直接取指）
- **要验证中断/PMP/低功耗**：Ibex（有 RVFI 接口，便于逐指令比对）
- **要验证 cache/MMU/虚拟内存**：CVA6 或 VexRiscv（可配 MMU）
- **要验证乱序与性能**：BOOM
- **要完整软件栈（OpenSBI + Linux）**：Rocket Chip

用开源核做**参考模型**时，优先选带 RVFI（RISC-V Formal Interface）的核：RVFI 能把每条指令的 PC、寄存器写回、内存访问导出，直接与 DUT 逐指令比对，比事务级模型更容易定位差异。

---

## 3. 最小可运行环境的组成

```text
        ┌────────────┐   AXI/TileLink   ┌──────────────┐
        │  CPU core  │◄────────────────►│ 总线 fabric   │
        │ (DUT/模型) │                  └──────┬───────┘
        └─────┬──────┘                         │
              │ 中断                           ├── 指令/数据存储（含镜像）
        ┌─────▼──────┐                         ├── boot ROM
        │ CLINT/PLIC │                         ├── UART（打印 PASS/FAIL）
        └────────────┘                         ├── 定时器
                                               └── default slave（返回 DECERR）
```

必备组件与最小要求：

| 组件 | 最小要求 | 常见坑 |
|------|---------|--------|
| 时钟/复位 | 复位至少保持若干周期，异步复位同步释放 | 镜像未加载完就释放复位 |
| 指令存储 | 可预加载 hex/elf，取指不会读到 X | 未初始化区域返回 X 导致译码随机 |
| 数据存储 | 支持非对齐访问策略（按 DUT 实现） | 大小端、字节使能处理错 |
| 总线 fabric | 支持 DUT 的突发与 outstanding 能力 | 从设备不支持突发导致挂死 |
| default slave | 未映射地址返回 DECERR | 无响应，CPU 永远等 |
| UART | 能被 TB 解析出字符 | 波特率与时钟频率不匹配 |
| CLINT/PLIC | `mtime/mtimecmp` 可用 | `mtimecmp` 未初始化导致中断洪水 |

---

## 4. CPU 在仿真环境中如何跑起来

这一节是核心：**CPU 从复位到执行第一条指令，需要环境配合完成五件事**。

### 4.1 第一步：时钟与复位

- 复位必须是"镜像就绪后才释放"，而不是固定等待 N 个周期
- 复位释放用同步释放，避免亚稳态
- 复位释放后第一个时钟沿，CPU 才从复位向量取指

### 4.2 第二步：镜像我加载

镜像有三种加载方式，按 DUT 能力选择：

| 方式 | 做法 | 适用 |
|------|------|------|
| 预加载存储 | TB 里 `$readmemh` 把 hex 读进存储器模型 | 核没有 boot ROM、验证早期 |
| boot ROM 引导 | ROM 里放固件，从串口/JTAG 下载主体 | Rocket Chip 等带 BootROM 的 SoC |
| 后门写入 | 通过 RAL backdoor 或层次化路径直接写存储器 | 需要跳过总线时序时 |

`$readmemh` 的格式要求：**每行一个 32/64 位字，地址连续，字对齐**；`objcopy -O verilog` 输出的 hex 通常已满足，但需要确认是否带 `@地址` 段标记（部分核的存储器模型不支持段标记）。

### 4.3 第三步：复位释放与取指

```systemverilog
module boot_ctrl (
    input  logic clk,
    input  logic por_rst_n,     // 上电复位
    input  logic image_ready,   // 镜像加载完成（TB 在 $readmemh 之后拉高）
    output logic core_rst_n
);
    int unsigned stable_cnt;

    always_ff @(posedge clk or negedge por_rst_n) begin
        if (!por_rst_n) begin
            stable_cnt <= 0;
            core_rst_n <= 1'b0;
        end else if (!image_ready) begin
            stable_cnt <= 0;
            core_rst_n <= 1'b0;
        end else if (stable_cnt < 16) begin
            stable_cnt <= stable_cnt + 1;
            core_rst_n <= 1'b0;
        end else begin
            core_rst_n <= 1'b1;
        end
    end
endmodule
```

要点：

- `image_ready` 是**握手信号**，不是延时；镜像没加载完绝不放复位
- 释放后再保持 16 拍，给复位同步器与存储器初始化留时间
- 若 DUT 有独立 debug 复位，需要分别控制

复位释放后，核从复位向量取指。复位向量地址由核参数决定，常见取值：

| 核 | 复位向量典型值 | 来源 |
|----|---------------|------|
| PicoRV32 | `0x0000_0000` | `RESET_VECTOR` 参数 |
| Ibex | 由 `boot_addr_i` 指定 | 顶层输入 |
| CVA6 / VexRiscv | `0x8000_0000` | 核配置 |
| Rocket Chip | `0x0001_0000`（BootROM） | `reset_vector` |

### 4.4 第四步：启动代码接管

CPU 取到的是启动代码（crt0），它负责把 C 运行环境准备好：

```c
extern unsigned int _stack_top;
extern unsigned int __bss_start;
extern unsigned int __bss_end;
void main(void);

void _start(void)
{
    /* 1) 设置栈指针：必须在任何函数调用之前 */
    __asm__ volatile ("mv sp, %0" :: "r"(&_stack_top));

    /* 2) 清零 bss：未清零会导致全局变量是随机值 */
    for (unsigned int *p = &__bss_start; p < &__bss_end; p++)
        *p = 0;

    /* 3) 关闭机器模式中断（按需），再进 main */
    main();

    /* 4) main 不应返回；返回则死循环等结束判定 */
    for (;;) { }
}
```

链接脚本要保证入口地址与复位向量一致：

```text
ENTRY(_start)
SECTIONS
{
  . = 0x80000000;
  .text : { *(.text.init) *(.text*) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }
  __bss_start = .;
  .bss : { *(.bss*) *(COMMON) }
  __bss_end = .;
  . = ALIGN(16);
  _stack_top = . + 0x1000;
}
```

### 4.5 第五步：测试用例等待"跑完"

TB 不能靠固定延时判断 CPU 跑完，必须等固件给出的显式信号：

```systemverilog
class boot_smoke_test extends uvm_test;
    `uvm_component_utils(boot_smoke_test)

    virtual soc_if vif;
    localparam int unsigned BOOT_TIMEOUT = 200000;   // 看门狗，不是同步手段

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual soc_if)::get(this, "", "vif", vif))
            `uvm_fatal("BOOT", "未获取到 vif")
    endfunction

    virtual task run_phase(uvm_phase phase);
        phase.raise_objection(this);

        // 等待固件写出的结束标志（UART 打印 PASS 或 tohost 写 1）
        fork
            begin
                wait (vif.fw_done === 1'b1);
                if (vif.fw_status === 1'b1)
                    `uvm_info("BOOT", "固件报告 PASS", UVM_LOW)
                else
                    `uvm_error("BOOT", "固件报告 FAIL")
            end
            begin
                #(BOOT_TIMEOUT);
                `uvm_error("BOOT", "启动超时：未收到固件结束信号")
            end
        join_any
        disable fork;

        phase.drop_objection(this);
    endtask
endclass
```

三条判定规则：

- 结束信号必须来自**固件行为**（写 tohost / 打印 PASS / 写 magic 地址），不能是"仿真跑了多久"
- 看门狗只用于兜底超时，超时必须报错
- 固件 FAIL 与超时是两类失败，回归统计时分开计数

---

## 5. 镜像与工具链

### 5.1 编译与转换

```bash
# 1) 编译（裸机、无标准库）
riscv32-unknown-elf-gcc -march=rv32imc -mabi=ilp32 \
    -nostdlib -nostartfiles -T link.ld \
    -o firmware.elf crt0.S main.c

# 2) 转成存储器模型可读的格式
riscv32-unknown-elf-objcopy -O verilog firmware.elf firmware.hex
# 若工具链不支持 verilog 输出，用 binary 再由 TB 搬运
riscv32-unknown-elf-objcopy -O binary firmware.elf firmware.bin

# 3) 反汇编核对入口与首条指令
riscv32-unknown-elf-objdump -d firmware.elf | head -40
```

### 5.2 结束后写 tohost（RISC-V Tests 约定）

```asm
# 约定：向 tohost 地址写 1 表示 PASS，写 (test_id << 1) | 1 表示 FAIL
.equ TOHOST, 0x80001000

pass:
    li   t0, TOHOST
    li   t1, 1
    sw   t1, 0(t0)
1:  j    1b

fail:
    li   t0, TOHOST
    li   t1, 0x3          # (1 << 1) | 1
    sw   t1, 0(t0)
1:  j    1b
```

TB 侧需要在总线上监视对该地址的写操作，或让存储器模型在命中时置 `fw_done`。

### 5.3 常见镜像问题

- `-march` 与 DUT 实际 ISA 不一致（例如 DUT 无 C 扩展却编了压缩指令）
- `link.ld` 入口地址与复位向量不一致，CPU 取到的是空区域
- 没有 `-nostdlib`，链接进 `printf` 后触发未实现的系统调用
- hex 文件带段标记 `@`，存储器模型不支持导致加载错位
- bss 未清零，全局变量初值随机

---

## 6. 虚拟 CPU（ISS）后端

当验证对象是**互连与外设**而不是核本身时，可以用指令级模型（ISS）替代 RTL CPU，速度可快一到两个数量级。

### 6.1 接口语义必须明确

| 操作 | 正确语义 | 错误做法 |
|------|---------|---------|
| `load_elf` | 解析 ELF 段，按物理地址写入存储器 | 只把文件原样拷进起始地址 |
| `wait_done` | 等固件显式写结束标志 | 用固定延时代替 |
| `wait_irq` | 注入中断并等固件响应 | 不注入中断直接返回 |
| 不支持的操作 | 显式告警/报错 | 静默返回成功 |

```systemverilog
virtual class cpu_backend extends uvm_object;
    virtual task load_elf(string path);
        `uvm_error("BACKEND", $sformatf("load_elf 未实现: %s", path))
    endtask

    virtual task wait_done(output bit pass);
        pass = 1'b0;
        `uvm_error("BACKEND", "wait_done 未实现")
    endtask

    virtual task wait_irq(int unsigned irq_id);
        `uvm_error("BACKEND", $sformatf("wait_irq 未实现 (irq=%0d)", irq_id))
    endtask
endclass

class iss_backend extends cpu_backend;
    `uvm_object_utils(iss_backend)

    function new(string name = "iss_backend");
        super.new(name);
    endfunction

    virtual task load_elf(string path);
        int rc;
        rc = $system($sformatf("iss_loader --elf %s --mem %s", path, MEM_NODE));
        if (rc != 0)
            `uvm_fatal("ISS", $sformatf("ELF 加载失败: %s (rc=%0d)", path, rc))
    endtask

    virtual task wait_done(output bit pass);
        bit done;
        done = 0;
        while (!done)
            poll_mem(TOHOST_ADDR, done, pass);   // 轮询 tohost，命中即返回
    endtask

    virtual task wait_irq(int unsigned irq_id);
        `uvm_warning("ISS", $sformatf("当前后端不支持中断注入 (irq=%0d)，请改用 RTL 核", irq_id))
    endtask
endclass
```

原则：**不支持的语义要明确告警或失败，不能让用例"看起来通过了"**。中断注入不支持却静默返回，会让所有中断相关用例变成假通过。

---

## 7. 结束判定与调试

### 7.1 四种结束判定

| 方式 | 实现 | 优点 | 缺点 |
|------|------|------|------|
| tohost | 固件写约定地址 | 与 riscv-tests 兼容 | 需要总线监视或存储器命中 |
| UART PASS | 固件打印固定字符串 | 直观 | 依赖 UART 与波特率 |
| magic 寄存器 | 写自定义外设寄存器 | 简单 | 需要 DUT 有该外设 |
| ecall + 仿真器 | 仿真器截获 ecall | 无需外设 | 依赖仿真器支持 |

### 7.2 启动失败的分层定位

按顺序查，基本能定位 90% 的启动问题：

1. **有没有时钟/复位**：看 `core_rst_n` 是否抬起
2. **有没有取指**：看取指总线是否出现 `RESET_VECTOR`
3. **取指数据对不对**：比对存储器中该地址的内容与反汇编
4. **有没有往前走**：看 PC 是否单调推进（或出现预期的跳转）
5. **有没有卡在总线**：看是否长时间无握手
6. **有没有异常洪水**：看 `mcause/mepc` 是否被反复置位

---

## 8. 验证点与断言

### 8.1 启动相关断言

```systemverilog
// 1) 复位释放后必须在有限拍内从复位向量取指
property p_first_fetch_from_reset_vector;
    @(posedge clk) disable iff (!core_rst_n)
    $rose(core_rst_n) |-> ##[1:16] (ifetch_valid && (ifetch_addr == RESET_VECTOR));
endproperty

assert property (p_first_fetch_from_reset_vector)
else `uvm_error("RV_BOOT", "复位后未从复位向量取指")

// 2) 取指地址对齐：无 C 扩展时必须是 4 字节对齐
property p_ifetch_align;
    @(posedge clk) disable iff (!core_rst_n)
    ifetch_valid |-> (ifetch_addr[1:0] == 2'b00);
endproperty

assert property (p_ifetch_align)
else `uvm_error("RV_BOOT", $sformatf("取指地址未对齐: 0x%0h", ifetch_addr))
```

> 若 DUT 支持 C 扩展，对齐条件改为 `ifetch_addr[0] == 1'b0`（2 字节对齐）。

### 8.2 功能验证点

| 类别 | 验证内容 |
|------|---------|
| ISA 指令 | 算术/逻辑/移位/分支/跳转/加载存储/CSR 指令语义 |
| 异常 | 非法指令、非对齐访问、断点、越界（PMP） |
| 中断 | 定时器中断、外部中断、软件中断、嵌套与优先级 |
| CSR | `mstatus/mie/mip/mtvec/mepc/mcause` 读写与副作用 |
| 特权 | 机器态与用户态切换、`ecall/ebreak` 行为 |
| 存储器 | 非对齐访问策略、字节使能、原子操作（A 扩展） |
| 总线 | 突发长度、outstanding、错误响应处理 |
| 复位 | 上电复位、热复位、调试复位的影响范围 |

### 8.3 用 RVFI 做逐指令比对

带 RVFI 的核（如 Ibex）可导出每条指令的 `pc / insn / rd / rd_wdata / mem_addr / mem_wdata`。验证方法：

- DUT 侧通过 RVFI 输出指令序列
- 参考模型（ISS 或另一个核的 RVFI）输出同样序列
- 逐条比对 `pc + insn + 写回值`，第一处不一致即为出错点

这比事务级 scoreboard 的定位精度高一个数量级，是核级验证的首选手段。

---

## 9. 测试程序与覆盖率

### 9.1 现成测试集

| 套件 | 内容 | 用途 |
|------|------|------|
| riscv-tests（`isa/rv32ui-p-*`） | 单指令定向测试 | ISA 冒烟与回归 |
| riscv-arch-test | 架构一致性测试（含签名比对） | 指令语义合规 |
| compliance tests | 官方合规测试 | 签核参考 |
| CoreMark / Dhrystone | 基准程序 | 性能与长序列稳定性 |

使用方式：把测试 ELF 加载到复位向量，跑完读 tohost；`p` 结尾的用例自带 PASS/FAIL 判定。

### 9.2 覆盖率模型

```systemverilog
class rv_cov extends uvm_subscriber #(rv_txn);
    `uvm_component_utils(rv_cov)

    rv_txn tr;
    covergroup cg_isa;
        option.per_instance = 1;

        cp_op: coverpoint tr.op {
            bins alu    = {OP_ADD, OP_SUB, OP_AND, OP_OR, OP_XOR};
            bins shift  = {OP_SLL, OP_SRL, OP_SRA};
            bins branch = {OP_BEQ, OP_BNE, OP_BLT, OP_BGE};
            bins jump   = {OP_JAL, OP_JALR};
            bins mem    = {OP_LW, OP_SW, OP_LB, OP_SB};
            bins csr    = {OP_CSRRW, OP_CSRRS, OP_CSRRC};
        }

        cp_exc: coverpoint tr.exception {
            bins none        = {EXC_NONE};
            bins illegal     = {EXC_ILLEGAL};
            bins misalign    = {EXC_MISALIGN};
            bins ecall       = {EXC_ECALL};
        }

        cp_priv: coverpoint tr.priv {
            bins machine = {PRV_M};
            bins user    = {PRV_U};
        }

        cx_op_exc: cross cp_op, cp_exc;
    endgroup

    function new(string name, uvm_component parent);
        super.new(name, parent);
        cg_isa = new();
    endfunction

    virtual function void write(rv_txn t);
        tr = t;
        cg_isa.sample();
    endfunction
endclass
```

覆盖要点：

- ISA 指令按功能分组建 bin，不要一条指令一个 bin（会失控）
- 异常 × 指令的交叉是发现"某些指令异常处理错"的关键
- 中断覆盖单独建：中断源 × 优先级 × 响应时机（在指令边界/长指令中）
- 总线覆盖复用 AXI/TileLink 的现成 covergroup，不重复造

---

## 10. 常见挂死与错误写法

| 现象 | 根因 | 修正 |
|------|------|------|
| 复位释放后总线上没有任何取指 | 复位没真正释放，或复位向量地址错 | 先看 `core_rst_n` 与首笔取指地址 |
| 取指数据全 X | 镜像没加载到该地址 / hex 格式不匹配 | 打印存储器内容与反汇编比对 |
| PC 停在 0 或原地跳 | 入口地址为空区域，或跳转指令编码错 | 核对链接脚本与 `-march` |
| 进去就异常洪水 | `mtvec` 未初始化、`mtimecmp` 为 0 | 初始化 CSR 与定时器 |
| 跑到一半挂死 | 访问未映射地址且 default slave 无响应 | 未映射地址必须返回 DECERR |
| UART 输出乱码 | 波特率分频与时钟频率不匹配 | 用实际仿真时钟频率重算分频 |
| 全局变量初值随机 | bss 未清零 | crt0 中先清零 bss |
| 用固定延时判断跑完 | 固件可能更早/更晚结束 | 等 tohost/UART 的显式信号 |
| ISS 后端静默跳过中断 | 不支持的语义未告警 | 不支持必须 `uvm_warning/error` |
| 只跑一个镜像就认为核可用 | 覆盖不到异常与边界 | 用 riscv-tests + 定向用例 |

---

## 11. 检查清单

**环境**

- [ ] 时钟/复位产生正确，复位为异步置位、同步释放
- [ ] 复位释放与镜像加载通过握手信号关联，不依赖固定拍数
- [ ] 存储器模型容量覆盖镜像范围，未初始化区域返回确定值
- [ ] 未映射地址有 default slave 返回错误响应
- [ ] UART 分频与仿真时钟一致

**启动**

- [ ] 复位向量与链接脚本入口一致
- [ ] 首笔取指地址等于复位向量（有断言）
- [ ] crt0 设置 sp、清零 bss、跳 main
- [ ] 结束判定来自固件显式信号，且 FAIL 与超时分开计数

**功能**

- [ ] ISA 指令、CSR、异常、中断按 vplan 覆盖
- [ ] PMP/MMU（若存在）越权与翻译失败路径已验证
- [ ] 中断优先级与嵌套行为符合预期
- [ ] 复位类型（上电/热/调试）影响范围已验证

**工具与流程**

- [ ] `-march` 与 DUT 实际 ISA 一致
- [ ] 镜像生成与加载流程脚本化、可重复
- [ ] ISS 后端不支持的语义有显式告警
- [ ] riscv-tests 等现成套件纳入回归
