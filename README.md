# DV Skills - 资深芯片验证工程师技能库

[[reply_to_current]]

本仓库是资深芯片验证工程师的经验沉淀库，聚焦核心验证技术。

## 核心能力

### 边界值分析（Boundary Value Analysis）
**验证工程师最该掌握的基本功**

边界值分析是芯片验证中最基础也最重要的技术之一。大量工程实践表明，芯片Bug往往出现在边界条件附近，而非中点区域。

**为什么边界值更重要？**
- 硬件设计中的溢出、翻转条件通常发生在边界
- 协议规范的临界点容易被忽略
- 边界条件组合产生的Corner case更难发现

### 功能覆盖建模
学习设计有效的功能覆盖模型，包括：
- 单项覆盖点设计
- 交叉覆盖策略
- 状态机覆盖
- 时序序列覆盖

### 随机验证与约束
掌握约束随机的核心技巧：
- 合法域约束
- 权重分布
- 条件约束
- 互斥关系

### 覆盖率收敛
从初始验证到覆盖率收敛的完整策略：
- 覆盖率瓶颈分析
- 定向测试设计
- 迭代优化方法

## 仓库结构

```
dv_skills/
├── SKILL.md                          # 主技能定义
├── README.md                         # 本文档
├── dv_skills.skill                   # 打包的技能文件
├── references/
│   ├── boundary_value_analysis.md    # 边界值分析详解
│   ├── coverage_model_design.md       # 覆盖模型设计
│   └── verification_methodology.md   # 验证方法论
└── test/
    └── bva_examples.md                # 边界值分析示例
```

## 使用方法

### 在OpenClaw中加载本技能
将本仓库克隆到你的skills目录后，可以通过以下方式触发：
- 询问边界值分析相关问题
- 需要验证方案设计建议
- 覆盖率提升策略咨询

### 本地查阅
```bash
# 克隆仓库
git clone https://gitcode.com/MrYellowBread/dv_skills.git

# 查看边界值分析参考
cat references/boundary_value_analysis.md
```

## 知识积累

本仓库持续更新，欢迎提交PR分享你的验证经验和技巧。

### 贡献指南
1. 在references目录添加新的主题文档
2. 在test目录添加示例和测试点
3. 更新SKILL.md中的引用
4. 使用skill-creator重新打包

## 关联仓库

- [chip-verif-reviewer](https://gitcode.com/MrYellowBread/dv_reviewer) - 芯片验证测试点评审工具

## 关于作者

本skill由AI与资深芯片验证工程师协作构建，融合了行业最佳实践。

---
*持续学习，持续验证，做靠谱的芯片*
