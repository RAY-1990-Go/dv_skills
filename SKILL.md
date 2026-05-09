---
name: dv_skills
description: 资深芯片验证工程师技能库。源自"芯片验证日记"公众号知识沉淀和IMA知识库（UVM实战、UVM Primer等），聚焦边界值分析、UVM/SystemVerilog验证、约束随机、功能覆盖、覆盖率收敛、VIP使用、AMBA协议验证、低功耗验证等核心验证技术。
---

# DV Skills - 资深芯片验证工程师技能库

> 本技能库内容源自"芯片验证日记"公众号知识沉淀

## 核心定位

资深芯片验证工程师的经验沉淀库，聚焦以下核心能力：

| 领域 | 核心技能 |
|------|---------|
| 基础功 | 边界值分析、验证计划制定 |
| 协议验证 | AMBA(AXI/AHB/APB)、DDR、VIP使用 |
| 验证方法 | 约束随机、功能覆盖、覆盖率收敛 |
| 系统验证 | 多模块协作、低功耗验证 |
| 项目实践 | 验证流程管理、实战项目 |

## 验证流程管理

参考：芯片验证(Verification)流程管理完整指南

### 验证阶段划分

```
验证生命周期
├── 规划阶段
│   ├── 规格分析
│   ├── 验证计划制定
│   └── 覆盖模型设计
│
├── 环境构建
│   ├── 验证架构设计
│   ├── VIP集成
│   └── Reference Model开发
│
├── 执行阶段
│   ├── 随机验证
│   ├── 定向测试
│   └── 回归测试
│
└── Sign-off阶段
    ├── 覆盖率收敛
    ├── Bug追踪
    └── 文档归档
```

### 验证资源规划

| 资源类型 | 内容 |
|---------|------|
| 人力 | 验证工程师数量、技能要求 |
| 工具 | 仿真器、覆盖率工具、Emulator |
| 时间 | 进度计划、里程碑 |
| 硬件 | 服务器、验证板卡 |

## 核心验证技术

### 1. 边界值分析（Boundary Value Analysis）

**验证工程师最该掌握的基本功**

- 物理边界：硬件设计的物理限制
- 协议边界：接口协议的时序限制
- 配置边界：寄存器可配置范围
- 数据边界：数据有效范围

详见：`references/boundary_value_analysis.md`

### 2. VIP使用（Verification IP）

参考：Verification IP(VIP)使用文章汇总

**VIP应用场景：**
- 快速构建协议合规性测试
- 标准接口（AXI、DDR、USB、PCIe）验证
- VIP与DUT的桥接验证

**VIP选型考虑：**
- 协议覆盖完整性
- 可配置性和可扩展性
- 技术支持与文档

详见：`references/vip_usage.md`

### 3. AMBA协议验证

参考：分享一套学习AMBA的好资料

**AMBA协议家族：**

| 协议 | 特点 | 典型应用 |
|------|------|---------|
| APB | 简单、低功耗 | 配置寄存器、外设接口 |
| AHB | 高性能、同步 | 处理器总线、DMA |
| AXI | 高性能、非阻塞 | SoC互连、DDR控制器 |
| ACE | 缓存一致性 | 多核系统、CCI |
| CHI | 复杂、层次化 | 先进SoC互连 |

**AXI验证重点：**
- 突发传输：长度、尺寸、类型组合
- 地址对齐：不同size的对齐要求
- 握手信号：VALID/READY时序
- 读写通道：独立通道、 Outstanding
- 原子操作：LOCK、exclusive访问

详见：`references/amba_verification.md`

### 4. DDR/存储接口验证

参考：SDR/DDR/LPDDR/GDDR/HBM全系列资料

**DDR验证要点：**
- 初始化序列：功率限制、ZQ校准
- 刷新操作：自动刷新、自刷新
- bank管理：行激活、预充电
- 突发传输：BL4、BL8、自动预充电
- 时序参数：tRCD、tRP、tCL

详见：`references/ddr_verification.md`

### 5. 低功耗验证

参考：分享一些Low Power相关的好资料

**低功耗设计技术：**

| 技术 | 描述 | 验证重点 |
|------|------|---------|
| Clock Gating | 时钟门控 | 使能逻辑、功能正确性 |
| Power Gating | 电源关断 |  retention、isolation |
| DVFS | 动态电压频率调节 | 电压/频率切换序列 |
| DVS | 动态电压调节 | 电压变化路径 |
| Multi-Vth | 多阈值设计 | 泄漏功耗vs性能 |

**低功耗验证检查：**
- 功耗状态机（PSM）转换完整性
- Retention寄存器正确性
- Isolation cell功能
- Level Shifter正确性
- 复位释放顺序

详见：`references/low_power_verification.md`

### 6. 功能覆盖与收敛

**覆盖模型设计原则：**

1. **分层覆盖**
   - 系统级：使用场景、数据流
   - 集成级：接口协议、模块协作
   - 模块级：功能点、边界条件

2. **覆盖点类型**
   - 单项覆盖（Coverpoint）
   - 交叉覆盖（Cross）
   - 转换覆盖（Transition）
   - 序列覆盖（Sequence）

3. **覆盖率收敛策略**
   ```
   初始验证 → 随机发现 → 定向补充 → 迭代优化
   ```

详见：`references/coverage_model_design.md`

## 实战项目参考

参考：分享几个好的验证项目（从易到难）

### 项目难度分级

| 级别 | 项目类型 | 技能要求 |
|------|---------|---------|
| 入门 | 基础模块验证 | UVM基础、覆盖模型 |
| 中级 | 接口协议验证 | AMBA、DDR、VIP |
| 高级 | 复杂系统验证 | 层次化、Low Power |
| 专家 | 全芯片验证 | 系统集成、功耗 |

### 推荐学习路径

```
1. 基础：APB/AHB模块验证
   ↓
2. 进阶：AXI接口验证
   ↓
3. 专项：DDR存储验证
   ↓
4. 系统：多模块集成验证
   ↓
5. 高级：低功耗验证
```

## 知识体系

```
dv_skills/
├── SKILL.md                           # 主技能定义
├── README.md                          # 文档说明
├── dv_skills.skill                    # 打包技能文件
│
├── references/
│   ├── boundary_value_analysis.md      # 边界值分析
│   ├── coverage_model_design.md        # 覆盖模型设计
│   ├── verification_methodology.md     # 验证方法论
│   ├── vip_usage.md                   # VIP使用指南 [新增]
│   ├── amba_verification.md           # AMBA协议验证 [新增]
│   ├── ddr_verification.md            # DDR验证指南 [新增]
│   └── low_power_verification.md       # 低功耗验证 [新增]
│   └── uvm_verification.md               # UVM验证实战 [新增]
│
└── test/
    ├── bva_examples.md                 # 边界值示例
    ├── vip_test_examples.md           # VIP测试示例 [新增]
    └── amba_test_examples.md          # AMBA测试示例 [新增]
```

## 来源标注

本技能库内容主要源自"芯片验证日记"公众号的经验分享，包括但不限于：

- 验证流程管理最佳实践
- VIP使用技巧与避坑指南
- AMBA协议深入理解
- DDR/LPDDR验证经验
- 低功耗验证方法
- 实战项目分享

---
*持续学习，持续验证，做靠谱的芯片*
