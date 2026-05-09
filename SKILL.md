---
name: dv_skills
description: 资深芯片验证工程师技能库。聚焦边界值分析、功能覆盖、随机验证、覆盖率收敛等核心验证技术。当需要进行验证方案设计、测试点分析、边界条件挖掘、覆盖率提升时使用该skill。
---

# DV Skills - 资深芯片验证工程师技能库

## 核心定位

本skill是资深芯片验证工程师的经验沉淀，聚焦以下核心能力：
- 边界值分析（Boundary Value Analysis）
- 功能覆盖建模（Functional Coverage）
- 随机验证与约束（Random Verification & Constraints）
- 覆盖率收敛策略（Coverage Closure）
- 验证计划与测试点管理

## 核心话题

### 1. 边界值分析（Boundary Value Analysis）
边界值分析是验证工程师最该掌握的基本功。

**核心原则：**
- Bug往往出现在边界条件附近
- 测试"边界值"和"边界值附近"比测试中点更有效率
- 边界值选取：min, min-1, min+1, max, max-1, max+1, typ

**边界值类型：**

| 类型 | 描述 | 示例 |
|------|------|------|
| 物理边界 | 硬件设计的物理限制 | 32位计数器最大4,294,967,295 |
| 协议边界 | 接口协议的时序限制 | AXI突发长度最大256 |
| 配置边界 | 寄存器可配置范围 | 频率设置范围100MHz-2GHz |
| 数据边界 | 数据有效范围 | 有符号数-128到127 |

**边界值分析流程：**
1. 识别输入参数的合法范围
2. 确定边界值（min, max）
3. 识别临界条件（overflow, underflow, wrap-around）
4. 设计边界测试用例
5. 验证边界行为是否符合规范

### 2. 功能覆盖（Functional Coverage）

**覆盖模型设计：**
```
covergroup cfg_reg_write;
    option.per_instance = 1;
    
    // 寄存器地址覆盖
    addr: coverpoint reg_addr {
        bins valid[] = {[0x0000:0xFFFF]};
        bins reserved = {0xFFFF};
    }
    
    // 写数据覆盖
    data: coverpoint write_data {
        bins zeros = {0};
        bins max = {'hFFFF_FFFF};
        bins random = default;
    }
    
    // 交叉覆盖
    addr_x_data: cross addr, data;
endgroup
```

**覆盖点类型：**
- **单项覆盖（Point）**: 单个变量的值域覆盖
- **交叉覆盖（Cross）**: 多个变量组合覆盖
- **转换覆盖（Transition）**: 状态机状态转换覆盖
- **顺序覆盖（Sequence）**: 时序序列覆盖

### 3. 随机验证与约束（Random with Constraints）

**约束随机策略：**
```systemverilog
class trans_seq extends uvm_sequence;
    rand bit [31:0] addr;
    rand bit [31:0] data;
    rand bit [2:0]  burst_len;
    
    constraint addr_align {
        addr[1:0] == 2'b00;  // 4字节对齐
        addr inside {[0x1000:0xFFFF_FFF0]};
    }
    
    constraint burst_limit {
        burst_len inside {[1:16]};
    }
endclass
```

**常见约束模式：**
- 合法域约束（Valid Range）
- 权重约束（Weighted Distribution）
- 条件约束（Conditional）
- 互斥约束（Mutual Exclusive）

### 4. 覆盖率收敛（Coverage Closure）

**收敛策略：**

| 阶段 | 目标 | 方法 |
|------|------|------|
| 初始阶段 | 发现基础Bug | 随机验证+功能覆盖 |
| 中期阶段 | 填充覆盖空洞 | 定向测试+缺陷注入 |
| 后期阶段 | 边界Corner | 压力测试+错误注入 |

**覆盖率分析：**
1. 分析未覆盖点
2. 识别覆盖空洞原因
3. 设计定向测试用例
4. 迭代直到覆盖率达标

### 5. 验证层次（Verification Levels）

| 层级 | 缩写 | 验证重点 |
|------|------|---------|
| 系统级 | ST | 多模块协作、功耗、性能 |
| 集成级 | IT | 模块接口、协议一致性 |
| 模块级 | BT | 功能边界、错误处理 |
| 单元级 | UT | 信号级、状态机 |

## 快速使用

### 当需要进行边界值分析时：
1. 识别输入/配置参数
2. 确定 min, max, typ 值
3. 识别临界条件（overflow/underflow）
4. 生成边界测试用例

### 当需要提升覆盖率时：
1. 运行仿真获取覆盖率报告
2. 分析未覆盖点和覆盖空洞
3. 设计定向测试用例
4. 重新仿真验证

### 当需要设计验证方案时：
1. 分析设计规格
2. 划分验证层次
3. 定义覆盖模型
4. 制定验证计划

## 参考资料

- `references/boundary_value_analysis.md` - 边界值分析详解
- `references/coverage_model_design.md` - 覆盖模型设计指南
- `references/verification_methodology.md` - 验证方法论
