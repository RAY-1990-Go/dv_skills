---
name: dv_skills
version: "1.7.0"
description: |
  芯片前端验证工程师技能库。面向芯片前端验证（RTL仿真 + UVM + SystemVerilog + EDA工具）。

  触发场景：
  (1) UVM验证环境搭建、component/sequence/sequencer/driver编写
  (2) SystemVerilog约束随机（constraint/dist/solve before）、随机化失败排查
  (3) 覆盖模型与覆盖率收敛（covergroup/coverpoint/cross/bins）
  (4) AMBA协议验证（APB/AHB/AXI）、DDR、PCIe、RISC-V CPU启动验证
  (5) 寄存器模型RAL构建、mirror/predict/前后门访问
  (6) CDC跨时钟域验证（亚稳态/异步FIFO/握手同步）
  (7) 低功耗与UPF验证（isolation/retention/时钟门控/PSM）
  (8) 门级仿真与SDF标注、X传播；形式验证与等价性检查（formal/LEC）
  (9) Scoreboard与参考模型、DPI-C接入；验证计划vplan与回归体系
  (10) EDA工具使用（VCS/Questa/Verdi）、VIP集成
  (11) 测试点分层评审（ST/IT/BT/UT）、边界值分析、验证方法论
  (12) SVA断言（immediate/concurrent、implication、时序重复、bind）
  (13) 中断与复位验证（优先级/清除竞态/复位释放同步）
  (14) 低速外设接口（SPI/I2C/UART/GPIO/Timer/PWM）与SV验证基础设施（interface/clocking block）
  (15) 存储与内存控制器（eMMC/SD/SRAM/Flash/ECC/FIFO）
  (16) DMA控制器与数据一致性（描述符/链表/cache一致/对齐越界）
  (17) 缓存一致性协议（CHI/ACE/CCIX、snoop、MOESI）
  (18) 高速串行接口（Ethernet/USB/MIPI/SerDes）
---

# DV Skills - 芯片前端验证工程师技能库

> 芯片前端验证（RTL级验证）技能沉淀，聚焦 **UVM + SystemVerilog + EDA工具**。

---

## Core Philosophy

本技能库解决以下问题：

| ✅ 本技能库能做的事 | ❌ 本技能库不能做的事 |
|-------------------|---------------------|
| UVM验证环境搭建、component/sequence/factory基础 | 后端时序分析、功耗优化 |
| SystemVerilog约束随机（权重/条件/solve before） | 系统架构设计、算法开发 |
| 覆盖组/coverpoint/cross/收敛策略 | 物理实现、版图设计 |
| RAL寄存器模型构建与验证 | 模拟电路设计 |
| CDC跨时钟域验证（异步FIFO/握手同步） | 硅光/射频设计 |
| AMBA AXI/AHB/APB协议验证 | 封装设计 |
| VCS/Questa编译/仿真/覆盖率/调试 | 成品测试（ATE） |
| 验证方法论、测试点评审（ST/IT/BT/UT） | 嵌入式软件编写 |

**核心定位**：面向芯片前端验证工程师的 RTL 级仿真验证技能库，涵盖 UVM + SystemVerilog + EDA工具链。

---

## 知识结构

```
dv_skills/
├── references/
│   ├── boundary_value_analysis.md    # 边界值分析
│   ├── coverage_model_design.md      # 覆盖模型设计
│   ├── verification_methodology.md   # 验证方法论
│   ├── vip_usage.md                  # VIP使用
│   ├── amba_verification.md          # AMBA协议验证
│   ├── ddr_verification.md           # DDR验证
│   ├── low_power_verification.md     # 低功耗验证
│   ├── uvm_verification.md           # UVM基础
│   ├── sv_constraints.md             # SV约束随机
│   ├── uvm_advanced.md              # UVM进阶
│   ├── coverage_convergence.md       # 覆盖率收敛
│   ├── ral_verification.md          # 寄存器RAL验证
│   ├── cdc_verification.md          # CDC跨时钟域
│   ├── scoreboard_refmodel.md       # Scoreboard与参考模型
│   ├── vplan_regression.md          # 验证计划与回归
│   ├── pcie_verification.md         # PCIe验证
│   ├── riscv_verification.md        # RISC-V CPU验证
│   ├── gls_xprop.md                 # 门级仿真与X传播
│   ├── formal_verification.md       # 形式验证
│   ├── sva_assertions.md            # SVA断言
│   ├── sv_tb_infrastructure.md      # SV验证基础设施
│   ├── interrupt_reset.md           # 中断与复位
│   ├── peripheral_interfaces.md     # 低速外设接口
│   ├── memory_storage.md            # 存储与内存控制器
│   ├── dma_controller.md            # DMA控制器
│   ├── cache_coherency.md           # 缓存一致性
│   ├── highspeed_serial.md          # 高速串行接口
│   └── eda_tool_guide.md            # EDA工具指南
│
├── test/
│   ├── bva_examples.md               # 边界值分析示例
│   ├── vip_test_examples.md          # VIP测试示例
│   └── amba_test_examples.md         # AMBA协议测试示例
```

---

## Execution Flow

### Phase 0: 场景识别

**输入**：用户问题描述

**输出**：匹配的知识领域 + 参考文件

**判断逻辑**：

| 关键词/场景 | 匹配参考文件 |
|------------|-------------|
| UVM component/sequence/factory 基础 | `references/uvm_verification.md` |
| 约束随机技巧（权重/条件/solve before） | `references/sv_constraints.md` |
| phase/objection/config_db/layered sequence | `references/uvm_advanced.md` |
| 覆盖组/coverpoint/cross/收敛策略 | `references/coverage_convergence.md` |
| RAL模型构建、mirror/predict/update | `references/ral_verification.md` |
| 异步FIFO/握手同步/CDC检查清单 | `references/cdc_verification.md` |
| VCS/Questa编译/仿真/覆盖率/调试 | `references/eda_tool_guide.md` |
| AMBA AXI/AHB/APB协议验证 | `references/amba_verification.md` |
| 边界值分析/覆盖模型设计 | `references/coverage_model_design.md` |
| 验证方法论 | `references/verification_methodology.md` |
| VIP使用 | `references/vip_usage.md` |
| DDR验证 | `references/ddr_verification.md` |
| 低功耗验证 | `references/low_power_verification.md` |
| Scoreboard/reference model 设计（比对架构/DPI-C） | `references/scoreboard_refmodel.md` |
| 验证计划（vplan）/回归体系/覆盖率合并 | `references/vplan_regression.md` |
| PCIe 协议验证（TLP/LTSSM/MSI-X/AER） | `references/pcie_verification.md` |
| RISC-V CPU 启动与验证（复位/镜像/ISA/中断） | `references/riscv_verification.md` |
| 门级仿真/SDF/X 传播 | `references/gls_xprop.md` |
| 形式验证/等价性检查 | `references/formal_verification.md` |
| SVA 断言（immediate/concurrent/implication/bind） | `references/sva_assertions.md` |
| 中断与复位验证（优先级/清除竞态/复位释放同步） | `references/interrupt_reset.md` |
| 低速外设接口（SPI/I2C/UART/GPIO/Timer） | `references/peripheral_interfaces.md` |
| SV 验证基础设施（interface/clocking block/virtual interface） | `references/sv_tb_infrastructure.md` |
| 存储与内存控制器（eMMC/SD/SRAM/Flash/ECC/FIFO） | `references/memory_storage.md` |
| DMA 控制器与数据一致性（描述符/cache/对齐越界） | `references/dma_controller.md` |
| 缓存一致性协议（CHI/ACE/CCIX/snoop） | `references/cache_coherency.md` |
| 高速串行接口（Ethernet/USB/MIPI/SerDes） | `references/highspeed_serial.md` |
| 边界值分析实战示例（寄存器/接口边界测试点） | `test/bva_examples.md` |
| VIP 集成与测试序列示例 | `test/vip_test_examples.md` |
| AMBA 协议测试点示例 | `test/amba_test_examples.md` |

---

### Phase 1: 知识检索

**输入**：场景问题

**输出**：相关 reference 文件内容

**规则**：
- 根据 Phase 0 匹配结果读取对应 `references/*.md`
- 需要实战范例时读取 `test/*.md`（边界值/VIP/AMBA 测试点示例）
- 如需多个领域知识，组合多个文件内容
- 参考文件均为 Markdown 格式，可直接追加内容

---

### Phase 2: 方案构建

**输入**：Phase 1 检索结果 + 用户具体问题

**输出**：可执行的验证方案/代码示例/检查清单

**交付内容类型**：

| 问题类型 | 交付物 |
|---------|-------|
| 环境搭建 | UVM component hierarchy 示例、sequence 编写模板 |
| 约束随机 | constraint 代码示例、solve before 配置 |
| 覆盖模型 | covergroup/coverpoint/cross 定义、收敛策略 |
| 协议验证 | AXI/AHB/APB transaction 示例、VIP 配置 |
| CDC检查 | async FIFO 模型、握手同步时序、CDC checklist |
| 工具使用 | VCS/Questa 编译选项、Verdi 调试流程 |
| 测试评审 | ST/IT/BT/UT 分层评审、checklist 补充 |
| 结果比对 | scoreboard/refmodel 模板、按 ID 乱序比对、DPI-C 接入 |
| 回归与 sign-off | vplan 模板、Makefile/run_one.sh、失败判定与汇总表 |
| PCIe 验证 | TLP/Completion 检查器、BAR 协商、错误注入与覆盖率 |
| RISC-V 验证 | 启动流程（复位握手/镜像加载/crt0）、ISA 与中断检查、逐指令比对 |
| 门级/形式 | SDF 标注与时序违例、X 传播检查、属性证明与等价性检查 |
| 断言编写 | immediate/concurrent 断言模板、implication/时序重复、bind 绑定 |
| 中断/复位 | 中断源建模、优先级仲裁检查、复位释放同步器与断言 |
| 外设接口 | SPI/I2C/UART 驱动序列、FIFO 溢出/错误注入用例 |
| SV 基础设施 | interface/modport、clocking block、mailbox/semaphore 模板 |
| 存储控制器 | SRAM/Flash/eMMC/SD 读写序列、ECC 校验、FIFO 检查器 |
| DMA | 描述符/链表序列、cache flush/invalidate、对齐越界断言 |
| 缓存一致性 | CHI/ACE/CCIX 检查器、snoop 响应与写回断言、状态转换覆盖率 |
| 高速接口 | Ethernet/USB/MIPI/SerDes 序列、错误注入、性能统计 |

---

### Phase 3: 质量验证

**输入**：生成的方案/代码

**输出**：质量评估结果

**验证步骤**：

1. **语法与编译**：SV/UVM 代码可被 VCS 或 Questa 编译；`property` 必须写成 `assert property`，不留裸 `property`
2. **方法论一致性**：测试点按 ST/IT/BT/UT 分层；覆盖模型包含交叉覆盖；约束组合存在合法解（避免空解挂死）
3. **可运行性**：环境具备完整 phase/objection 生命周期；scoreboard/refmodel 可接入并比对；CDC 检查覆盖异步接口
4. **工具兼容**：不依赖单一厂商私有 API，VCS/Questa 均可编译
5. **回归自检**：交付前运行 `bash test_env/run_tests.sh`，全部 PASS 再交付

---

## 快速索引

### 按验证阶段

| 阶段 | 关注点 | 参考文件 |
|------|--------|---------|
| 规划 | 测试点分层、验证计划、边界值分析 | `references/verification_methodology.md`、`references/vplan_regression.md`、`references/boundary_value_analysis.md` |
| 环境构建 | UVM 环境、SV 基础设施、RAL、VIP、Scoreboard | `references/uvm_verification.md`、`references/uvm_advanced.md`、`references/sv_tb_infrastructure.md`、`references/ral_verification.md`、`references/vip_usage.md`、`references/scoreboard_refmodel.md` |
| 执行 | 约束随机、断言、协议验证、外设、存储、DMA、一致性、高速接口、CDC、中断复位、低功耗、门级/形式 | `references/sv_constraints.md`、`references/sva_assertions.md`、`references/amba_verification.md`、`references/peripheral_interfaces.md`、`references/memory_storage.md`、`references/dma_controller.md`、`references/cache_coherency.md`、`references/highspeed_serial.md`、`references/cdc_verification.md`、`references/interrupt_reset.md`、`references/low_power_verification.md`、`references/gls_xprop.md`、`references/formal_verification.md` |
| Sign-off | 覆盖模型、覆盖率收敛、回归与失败判定 | `references/coverage_model_design.md`、`references/coverage_convergence.md`、`references/vplan_regression.md` |

### 按知识领域

| 领域 | 参考文件 |
|------|---------|
| UVM基础（component/sequence/factory） | `references/uvm_verification.md` |
| UVM进阶（phase/objection/config_db/layered sequence） | `references/uvm_advanced.md` |
| SV约束随机（权重/条件/solve before） | `references/sv_constraints.md` |
| 覆盖模型设计（covergroup/coverpoint/cross） | `references/coverage_model_design.md` |
| 覆盖率收敛策略 | `references/coverage_convergence.md` |
| RAL寄存器模型 | `references/ral_verification.md` |
| CDC跨时钟域 | `references/cdc_verification.md` |
| AMBA协议（AXI/AHB/APB） | `references/amba_verification.md` |
| EDA工具（VCS/Questa/Verdi） | `references/eda_tool_guide.md` |
| VIP使用 | `references/vip_usage.md` |
| 边界值分析 | `references/boundary_value_analysis.md` |
| 验证方法论 | `references/verification_methodology.md` |
| DDR验证 | `references/ddr_verification.md` |
| 低功耗验证 | `references/low_power_verification.md` |
| Scoreboard/参考模型 | `references/scoreboard_refmodel.md` |
| 验证计划与回归 | `references/vplan_regression.md` |
| PCIe协议验证 | `references/pcie_verification.md` |
| RISC-V CPU验证 | `references/riscv_verification.md` |
| 门级仿真与X传播 | `references/gls_xprop.md` |
| 形式验证与等价性 | `references/formal_verification.md` |
| SVA 断言 | `references/sva_assertions.md` |
| 中断与复位 | `references/interrupt_reset.md` |
| 低速外设接口 | `references/peripheral_interfaces.md` |
| SV 验证基础设施 | `references/sv_tb_infrastructure.md` |
| 存储与内存控制器 | `references/memory_storage.md` |
| DMA 控制器 | `references/dma_controller.md` |
| 缓存一致性 | `references/cache_coherency.md` |
| 高速串行接口 | `references/highspeed_serial.md` |
| 实战示例（边界值/VIP/AMBA 测试点） | `test/bva_examples.md`、`test/vip_test_examples.md`、`test/amba_test_examples.md` |

---

## 覆盖模型设计原则

1. **分层覆盖**：系统级 → 集成级 → 模块级
2. **覆盖点**：单项 + 交叉 + 过渡 + 序列
3. **收敛策略**：定向 → 随机扩展 → 缺口填补 → 边界强化

---

## 覆盖率目标

| 类型 | 目标 | 说明 |
|------|------|------|
| 行覆盖 | >95% | 核心路径 |
| 分支覆盖 | >90% | 所有分支 |
| FSM覆盖 | 100% | 状态机全状态 |
| 功能覆盖 | 100% | 所有功能点 |

> 上表为**目标参考值**，非硬性 sign-off 线：功能覆盖难以达到 100% 时，走缺口分析 + waiver 流程（见 `references/coverage_convergence.md`），按项目风险与规模权衡。

---

## Hard Requirements

| # | 要求 | 说明 |
|---|------|------|
| HR-01 | 参考文件必须存在于 `references/` 目录 | 确保知识可追溯 |
| HR-02 | 代码示例必须符合 SystemVerilog/UVM 标准 | 语法正确、可编译 |
| HR-03 | 约束随机必须满足合法解存在 | 避免空解导致仿真挂死 |
| HR-04 | 覆盖模型必须包含交叉覆盖 | 单一 coverpoint 不足 |
| HR-05 | CDC检查必须覆盖异步接口 | 全同步设计除外 |
| HR-06 | 测试点必须分层（ST/IT/BT/UT） | 不得跳过分层 |
| HR-07 | 测试点必须按 ST/IT/BT/UT 分层评审 | 如已安装 `chip-verif-reviewer` 可配合使用 |

---

## 评审能力

配合 [chip-verif-reviewer](https://github.com/RAY-1990-Go/dv_reviewer/tree/cc/chip-verif-reviewer) skill 可对测试点进行分层评审：

| 层级 | 全称 | 说明 |
|------|------|------|
| ST | System Test | 系统级测试 |
| IT | Integration Test | 集成级测试 |
| BT | Block Test | 模块级测试 |
| UT | Unit Test | 单元测试 |

**评审流程**：先按 ST/IT/BT/UT 分层梳理测试点，再逐层查漏；如已安装可选的 `chip-verif-reviewer` 技能（仓库见上方链接），可直接调用其评审能力补充 checklist（未安装不影响本技能使用）。

---

## Quality Validation

| 检查项 | Pass | Fail Signal |
|--------|------|-------------|
| 覆盖模型完整性 | 包含行/分支/FSM/功能覆盖 | 仅单一覆盖类型 |
| 约束合法性 | 所有约束组合有解 | 约束冲突空解 |
| CDC覆盖 | 跨时钟域路径全覆盖 | 遗漏握手/FIFO接口 |
| UVM结构 | phase顺序正确、objection使用正确 | 忘记 raise_objection/drop_objection |
| EDA兼容性 | VCS/Questa 均可编译 | 仅单工具兼容 |
| 协议一致性 | AXI/AHB/APB 时序符合协议 | 违规操作（如未发 response 却读数据） |

---

## Taste Guidelines

### 好的验证实践 vs 差的验证实践

| 好的验证实践 ✅ | 差的验证实践 ❌ |
|----------------|-----------------|
| 分层覆盖（系统→集成→模块） | 所有测试堆在顶层 |
| 覆盖率驱动收敛 | 随机跑完就结束 |
| 约束基于实际协议 | 约束覆盖所有可能但无效 |
| 交叉覆盖发现bug | 只用单点覆盖 |
| CDC全面检查 | 仅做时钟同步忽略异步 |
| 测试点分层评审 | 直接写测试用例 |
| 定向+随机组合 | 纯随机无方向 |
| 边界值重点测 | 忽视corner case |

### 研究/实践品味

1. **方法论优先**：分层验证 > 扁平化
2. **覆盖率说话**：functional coverage 100% 是目标，不是凑数
3. **约束有意义**：每个 constraint 都对应实际场景
4. **边界值得重视**：corner case 是 bug 高发区
5. **评审不可省**：ST/IT/BT/UT 每层都要过

### 从不做的

- 约束覆盖不存在解的空间
- 跳过覆盖点交叉
- 忽略 CDC 跨时钟域风险
- 纯随机无定向补充
- 验收覆盖率低于目标就 Sign-off
- 跳过测试点评审直接写用例

---

*持续学习，持续验证*