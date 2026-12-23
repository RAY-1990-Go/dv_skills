# Changelog

本文件记录 dv_skills 的内容变更；版本号同步维护在 `SKILL.md` 的 front matter。

## 1.5.1 - 2026-12-22

### Changed

- `SKILL.md`：description 触发场景由 7 条扩展为 11 条，覆盖全部 20 个主题并补充英文关键词（DDR/PCIe/RISC-V/UPF/formal/LEC/SDF/X 传播等）
- `SKILL.md`：将 `test/` 三篇示例接入知识结构树、Phase 0 场景匹配表与快速索引
- `SKILL.md`：按验证阶段索引展开为「阶段-文档」映射表；Phase 3 质量验证补充可执行检查步骤；覆盖率目标表补充「目标参考值而非硬性 sign-off 线」说明
- `README.md`：安装示例补充 Claude Code 与 OpenClaw 的 skills 目录路径

## 1.6.0 - 2026-12-22

### Added

- 新增 `references/sva_assertions.md`：断言价值与分类、并发断言采样、implication、时序窗口与重复、系统函数、局部变量、bind、断言模板、常见错误、检查清单
- 新增 `references/interrupt_reset.md`：中断类型与源建模、中断控制器与优先级仲裁、验证场景与竞态、复位类型、复位释放同步、复位期间行为与断言、检查清单
- 新增 `references/peripheral_interfaces.md`：SPI / I2C / UART / GPIO / Timer / PWM / Watchdog 的协议、寄存器、FIFO、错误注入与检查清单
- 新增 `references/sv_tb_infrastructure.md`：interface/modport、clocking block、virtual interface、program、mailbox/semaphore、struct/enum、类型转换、TB 模式

### Changed

- 覆盖率检查扩展为 24 个主题；SKILL.md 的 description、知识结构、Phase 0/2、快速索引同步接入 4 篇新文档

## 1.7.0 - 2026-12-22

### Added

- 新增 `references/memory_storage.md`：SRAM / Flash 控制器、eMMC / SD、ECC（SEC-DED）、FIFO 专题
- 新增 `references/dma_controller.md`：描述符/链表、内存一致性与 cache 交互、对齐与越界、错误处理
- 新增 `references/cache_coherency.md`：MESI / MOESI、CHI / ACE / CCIX、snoop、状态转换与数据一致性
- 新增 `references/highspeed_serial.md`：Ethernet MAC/PCS、USB、MIPI CSI/DSI、SerDes、错误注入与性能

### Changed

- 覆盖率检查扩展为 28 个主题；SKILL.md 的 description、知识结构、Phase 0/2、快速索引同步接入 4 篇新文档

## 1.5.0 - 2026-12-22

### Added

- 新增 `references/gls_xprop.md`：门级与 RTL 的五类差异、输入与版本管理、VCS/Questa 编译与 `$sdf_annotate` 自检、setup/hold 的 corner 选择、时序违例统计脚本、X 语义与 `-xprop`、复位后 X 检查模块、`!==` 比对陷阱、门级测试集策略、七步排查与检查清单
- 新增 `references/formal_verification.md`：适用边界与选型、五类属性分类、属性/约束写法与假通过风险、VC Formal 与 JasperGold 流程、结果五态分类、七级收敛策略、反例归类、RTL 与网表等价性检查、形式化 CDC 结构与协议属性、检查清单

### Changed

- `uvm_verification.md` 移除书籍来源标注与书中示例字段（dmac/smac/pload），改为通用字段名与「基于 IEEE 1800.2 / UVM 1.2 与公开资料整理」的说明
- 覆盖率检查扩展为 20 个主题

## 1.4.0 - 2026-12-22

### Added

- 新增 `references/riscv_verification.md`：7 款开源核选型对比（PicoRV32/Ibex/VexRiscv/Rocket/BOOM/CVA6/SweRV）、最小可运行环境组件、CPU 跑起来的五步（时钟复位→镜像加载→复位握手→crt0 接管→结束判定）、复位向量对照、`boot_ctrl` 与 `boot_smoke_test` 示例、crt0 与链接脚本、镜像生成与 tohost 约定、ISS 后端语义与反模式、四种结束判定、启动失败分层定位、启动断言与 ISA/CSR/中断验证点、RVFI 逐指令比对、riscv-tests 与覆盖率模型、10 类挂死现象、检查清单
- 覆盖率检查扩展为 18 个主题

## 1.3.0 - 2026-12-22

### Added

- 新增 `references/pcie_verification.md`：分层与速率编码、BDF/ECAM/配置空间与 BAR 大小协商、TLP Fmt+Type 组合与八条事务规则、LTSSM 状态与升降速/降宽、三类流控信用、AER 错误分类与注入、INTx/MSI/MSI-X 与 D0~D3 电源状态、按 Tag 的 Completion 比对、SVA 与检查器示例、TLP×长度×Status 覆盖模型、18 个测试场景、11 条错误写法、检查清单
- 覆盖率检查扩展为 17 个主题

## 1.2.0 - 2026-12-22

### Added（内容补齐）

- 新增 `references/scoreboard_refmodel.md`：scoreboard 与 reference model 职责划分、三种比对架构（按序/按 key/算法级）、最小可用 scoreboard、AXI 按 ID 乱序比对、参考模型三层选择、DPI-C 接入、读写共享存储模型、错误响应与背压、9 类常见错误写法、检查清单
- 新增 `references/vplan_regression.md`：vplan 四层映射（特性→测试点→用例→覆盖 bin）、vplan 表格模板、六类测试点拆解方法、三类覆盖率与 waiver 管理、回归目录结构、Makefile/run_one.sh 模板、失败判定优先级与分类、回归汇总与 sign-off 条件、8 条反模式
- `SKILL.md`：知识结构、Phase 0 场景匹配、Phase 2 交付物、知识领域索引同步加入两篇新文档
- 覆盖率检查扩展为 16 个主题

## 1.1.0 - 2026-12-22

### Fixed（技术错误）

- DDR：修正 DDR3/DDR4 命令编码（原 9 条中 6 条错误：PRE/REF/MRS/WR/RD/PREA），补充 `ACT_n` 说明
- AMBA：APB 检查条件改为 setup/access 真实时序；AXI 删除恒真断言与 FIXED 对齐豁免，WRAP 长度改为 `AWLEN ∈ {1,3,7,15}`，WLAST 改为 beat 计数器判定
- CDC：修正时序图乱码；类内 `always` 改为 `run_phase` 采样；修正 MTBF 概念与公式
- 覆盖率：移除 coverpoint 表达式中的 `$past()`
- 低功耗：UPF 示例改为合法 IEEE 1801 语法；13 处伪 SVA 改为可编译 checker
- RAL：修正 `uvm_reg_field::configure` 参数顺序与 access 属性表（删除不存在的 `RW1`）
- SV：修正 `:=` / `:/` 权重语义
- UVM：删除乱码标识符与不存在的 `uvm_phase::m_current_phase`；修正 5 处 `task ... endfunction`
- EDA：修正 `-writetoplevels` 缺空格、`vsim -sv_lib` 误用、`urg` 输入类型与硬编码浏览器
- 文档结构：修正 TOC 锚点、类代码块配对、伪代码块语言标记

### Changed（工程能力）

- 测试框架重写：相对路径、逐项 PASS/FAIL、失败非零退出；新增断言配对、锚点、编码、类内 `always`、历史错误模式回归、打包一致性检查
- 新增 `test_env/build_package.py`，`dv_skills.skill` 重新打包（去除嵌套自身副本）
- 新增 GitHub Actions，push/PR 自动执行全部检查
- README 重写：目录树、克隆地址、能力边界、测试与打包流程
- `chip-verif-reviewer` 由硬依赖改为可选，链接指向 GitHub
- 新增 LICENSE（MIT）

## 1.0.0 - 2026-05-24

- 初始版本：UVM / SV / 覆盖率 / RAL / CDC / AMBA / DDR / 低功耗 / EDA / VIP / 方法论共 14 篇参考
