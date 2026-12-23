# DV Skills - 芯片前端验证技能库

面向芯片前端验证（RTL 仿真 + UVM + EDA 工具）的知识库与技能包，可配合支持 `SKILL.md` 的 AI 编码助手使用（Trae / Claude Code / OpenClaw 等）。

## 能力范围

| 领域 | 内容 |
|------|------|
| UVM 基础 | component / factory / phase / objection / sequence / TLM / config_db / callback |
| UVM 进阶 | 自定义 phase、drain_time、层级 sequence、寄存器集成 |
| SystemVerilog | 约束随机、`dist` 权重、条件约束、solve before、随机化失败处理 |
| 覆盖模型 | covergroup / coverpoint / cross / transition bins 设计与收敛策略 |
| 寄存器 RAL | `uvm_reg` / `uvm_reg_block`、mirror / predict / 前后门访问、access 属性 |
| CDC | 亚稳态、两级同步器、异步 FIFO、握手同步、CDC 检查清单 |
| AMBA | APB / AHB / AXI 协议检查器（可执行 SVA）与测试点 |
| DDR | 命令编码、初始化、tRC / tREFI / tRFC 检查、边界测试 |
| 低功耗 | UPF、功耗状态机、isolation / retention、时钟门控、唤醒 |
| EDA 工具 | VCS / Questa 编译仿真、覆盖率收集、Verdi 调试 |
| VIP | VIP 分类、集成方式、配置与序列编写 |
| 方法论 | 边界值分析、ST/IT/BT/UT 分层、测试点评审、覆盖率 sign-off |
| 结果比对 | scoreboard 架构、按 ID 乱序比对、reference model 三层选择、DPI-C 接入 |
| 计划与回归 | vplan 四层映射、覆盖率追踪与 waiver、Makefile/run_one.sh、失败判定与 sign-off |
| PCIe | TLP 事务规则、配置空间与 BAR、LTSSM、流控、AER、MSI-X、ASPM、完成匹配比对 |
| RISC-V | 开源核选型、最小可运行环境、复位与镜像握手、crt0/链接脚本、ISS 后端、ISA 与中断验证 |
| 门级与 X 传播 | GLS 输入与版本管理、SDF 标注自检、setup/hold corner、X 语义与复位后 X 检查 |
| 形式验证 | 属性分类与写法、assume 过强/过弱、收敛策略、反例分析、等价性检查、形式化 CDC |
| SVA 断言 | immediate/concurrent、implication、时序重复、系统函数、局部变量、bind、断言模板 |
| 中断与复位 | 中断类型/优先级/清除竞态、中断控制器、复位释放同步、复位期间行为 |
| 低速外设 | SPI / I2C / UART / GPIO / Timer / PWM / Watchdog 协议、FIFO、溢出与错误注入 |
| SV 基础设施 | interface/modport、clocking block、virtual interface、mailbox/semaphore、struct/enum |
| 存储与内存 | eMMC / SD / NAND / SRAM / Flash 控制器、ECC（SEC-DED）、FIFO 专题 |
| DMA | 描述符/链表、内存一致性与 cache 交互、对齐与越界、错误恢复 |
| 缓存一致性 | MESI/MOESI、CHI / ACE / CCIX、snoop、状态转换与数据一致性 |
| 高速串行 | Ethernet MAC/PCS、USB、MIPI CSI/DSI、SerDes、错误注入与性能 |

**明确不做**：后端时序/功耗优化、系统架构设计、物理实现与版图、模拟/射频电路、封装与 ATE。

## 仓库结构

```
dv_skills/
├── SKILL.md                          # 技能主文件（front matter + 执行流程 + 索引）
├── README.md                         # 本文档
├── CHANGELOG.md                      # 版本变更记录
├── LICENSE                           # MIT
├── dv_skills.skill                   # 打包产物（由 test_env/build_package.py 生成）
├── .github/workflows/ci.yml          # push/PR 自动执行全部检查
│
├── references/                       # 28 篇主题参考
│   ├── uvm_verification.md           # UVM 基础
│   ├── uvm_advanced.md               # UVM 进阶
│   ├── sv_constraints.md             # SV 约束随机
│   ├── coverage_model_design.md      # 覆盖模型设计
│   ├── coverage_convergence.md       # 覆盖率收敛
│   ├── ral_verification.md           # RAL 寄存器模型
│   ├── cdc_verification.md           # CDC 跨时钟域
│   ├── amba_verification.md          # APB/AHB/AXI 协议验证
│   ├── ddr_verification.md           # DDR 验证
│   ├── low_power_verification.md     # 低功耗与 UPF
│   ├── eda_tool_guide.md             # VCS/Questa/Verdi
│   ├── vip_usage.md                  # VIP 使用
│   ├── boundary_value_analysis.md    # 边界值分析
│   ├── verification_methodology.md   # 验证方法论
│   ├── scoreboard_refmodel.md        # Scoreboard 与参考模型
│   ├── vplan_regression.md           # 验证计划与回归体系
│   ├── pcie_verification.md          # PCIe 协议验证
│   ├── riscv_verification.md         # RISC-V CPU 验证
│   ├── gls_xprop.md                  # 门级仿真、SDF、X 传播
│   ├── formal_verification.md        # 形式验证与等价性检查
│   ├── sva_assertions.md             # SVA 断言
│   ├── sv_tb_infrastructure.md       # SV 验证基础设施
│   ├── interrupt_reset.md            # 中断与复位
│   ├── peripheral_interfaces.md      # 低速外设接口
│   ├── memory_storage.md             # 存储与内存控制器
│   ├── dma_controller.md             # DMA 控制器
│   ├── cache_coherency.md            # 缓存一致性
│   └── highspeed_serial.md           # 高速串行接口
│
├── test/                             # 示例与测试点
│   ├── bva_examples.md
│   ├── vip_test_examples.md
│   └── amba_test_examples.md
│
└── test_env/                         # 质量检查与打包
    ├── run_tests.sh                  # 一键执行全部检查
    ├── test_skill_format.sh
    ├── test_references.sh
    ├── test_code_examples.sh
    ├── test_coverage.sh
    ├── test_trigger.sh
    ├── test_sensitive_info.sh
    ├── build_package.py              # 生成 dv_skills.skill
    ├── README.md
    └── reports/                      # 运行后生成的日志与报告
```

## 安装与使用

### 安装到 AI 助手

把仓库放到助手的 skills 目录即可，例如：

```bash
git clone https://github.com/RAY-1990-Go/dv_skills.git
# Trae
cp -r dv_skills ~/.trae-cn/skills/dv_skills
# Claude Code
cp -r dv_skills ~/.claude/skills/dv_skills
# OpenClaw（以实际配置为准）
cp -r dv_skills ~/.openclaw/skills/dv_skills
```

安装后，以下问题会自动匹配本技能：

- 搭建 UVM 环境、写 sequence / driver / scoreboard
- 约束随机写法、随机化无解排查
- covergroup / cross 设计、覆盖率收敛
- RAL 建模、mirror / predict / backdoor
- CDC 同步器、异步 FIFO、握手检查
- APB / AHB / AXI 协议检查与 SVA
- DDR 初始化、刷新、时序检查
- UPF / 低功耗状态机验证
- VCS / Questa 编译与覆盖率流程
- 测试点分层评审（ST/IT/BT/UT）

### 本地查阅

```bash
# 按需查看单篇文档
cat references/amba_verification.md
cat references/cdc_verification.md
```

## 质量检查

```bash
bash test_env/run_tests.sh
```

检查项（全部必须通过，任一项失败即返回非零）：

| 检查 | 内容 |
|------|------|
| SKILL.md 格式 | front matter 字段、description 长度与触发场景、索引与 references 一致、代码围栏成对、无硬编码路径 |
| references 完整性 | 数量、非空、H1 标题、`property` 必须被 `assert`/`assume`、TOC 锚点有效、无重复二级标题、无乱码 |
| 代码示例 | module/class/function/task 配对、类内无 `always`、SV 代码块不混表格、历史错误模式回归 |
| 主题覆盖 | 28 个主题必须落在对应文档且关键词齐全 |
| 触发条件 | 领域关键词、具体技术名词、无厂商锁定、能力边界清晰 |
| 敏感信息 | 绝对路径、内网 IP、密钥、内部/版权标记、行首来源标注 |
| 打包一致性 | `dv_skills.skill` 与仓库逐文件一致，无缺失条目、无嵌套副本 |

报告的生成与日志输出到 `test_env/reports/`（`final_report.md` + 各测试 `*.log`），该目录不纳入版本管理。GitHub Actions 会在 push / PR 时自动执行同一套检查。

## 维护约定

1. 新增 `references/xxx.md` 后，必须同步更新 `SKILL.md` 的索引与场景匹配表
2. 代码示例必须是能编译的完整片段，断言必须写成 `assert property`，不要留裸 `property`
3. 提交前执行 `bash test_env/run_tests.sh`，全部通过后再执行 `python3 test_env/build_package.py` 重新打包（Windows 下命令为 `python`）
4. `dv_skills.skill` 是构建产物，不要手工解压后改内容再加回去
5. 版本号与变更记录同步维护在 `SKILL.md` front matter 与 `CHANGELOG.md`

## 关联技能

- [chip-verif-reviewer](https://github.com/RAY-1990-Go/dv_reviewer/tree/cc/chip-verif-reviewer)：可选的测试点分层评审技能（ST/IT/BT/UT），与本库配合使用；未安装不影响本库功能

```bash
# 安装可选的评审技能
git clone -b cc https://github.com/RAY-1990-Go/dv_reviewer.git
cp -r dv_reviewer/chip-verif-reviewer ~/.trae-cn/skills/chip-verif-reviewer
```

---

*持续学习，持续验证，做靠谱的芯片*
