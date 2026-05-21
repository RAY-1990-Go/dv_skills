# DV Skills 测试框架

## 一、测试环境说明

本测试框架用于验证 dv_skills 技能库的质量和完整性，确保技能符合格式规范、内容覆盖完整、代码示例有效、触发条件准确，且不含敏感信息。

## 二、快速开始

```bash
cd /root/.openclaw/workspace/dv_skills/test_env
bash run_tests.sh
```

## 三、执行流程

`run_tests.sh` 按以下顺序依次执行 6 个测试脚本：

| 顺序 | 测试脚本 | 权重 | 说明 |
|------|----------|------|------|
| 1 | `test_skill_format.sh` | 15% | SKILL.md 格式规范性 |
| 2 | `test_references.sh` | 10% | references 文件完整性 |
| 3 | `test_code_examples.sh` | 25% | 代码示例有效性 |
| 4 | `test_coverage.sh` | 40% | 内容主题覆盖率 |
| 5 | `test_trigger.sh` | 5% | 技能触发条件 |
| 6 | `test_sensitive_info.sh` | 5% | 敏感信息扫描 |

执行流程：
1. 创建 `reports/` 目录（如不存在）
2. 按顺序执行 6 个测试脚本，每个脚本的输出同时打印到终端和写入对应 `.log` 文件
3. 从各测试日志中提取分数（`SCORE: X/100` 格式）
4. 按权重计算加权总分
5. 生成 `reports/final_report.md`
6. 与交付线（75分）比较，输出 PASS 或 FAIL

## 四、输出报告

### reports/final_report.md（最终测试报告）

包含：
- 各测试项得分及加权得分汇总表
- PASS / FAIL 判定结果
- 各详细日志文件的路径索引

### reports/test_*.log（各测试项详细日志）

| 日志文件 | 对应测试 |
|----------|----------|
| `test_skill_format.log` | SKILL.md 格式规范性 |
| `test_references.log` | references 文件完整性 |
| `test_code_examples.log` | 代码示例有效性 |
| `test_coverage.log` | 内容主题覆盖率 |
| `test_trigger.log` | 技能触发条件 |
| `test_sensitive_info.log` | 敏感信息扫描 |

每个日志文件以 `SCORE: X/100` 结尾，便于脚本提取分数。

## 五、分项测试说明

### 1. test_skill_format.sh — SKILL.md 格式规范性

检查主技能文件 `SKILL.md` 是否符合 OpenClaw 技能规范，包括：
- 必要字段（name、description、triggers 等）是否完整
- Markdown 格式是否规范（标题层级、列表、代码块等）
- 文件是否存在且可读

### 2. test_references.sh — references 文件完整性

验证 `references/` 目录下的所有参考文档是否：
- 文件齐全（无缺失引用的文档）
- 文件非空、内容完整
- 必要的参考文献数量达标

### 3. test_code_examples.sh — 代码示例有效性

检查所有代码示例（出现在 SKILL.md 及 references 文档中的代码块）：
- 语法基本正确
- 非占位符或 TODO 类伪代码
- 示例具有实际参考价值

### 4. test_coverage.sh — 内容主题覆盖率

评估技能库对芯片验证核心领域的覆盖程度，包括：
- 边界值分析（Boundary Value Analysis）
- VIP 使用（Verification IP）
- AMBA 协议验证（APB/AHB/AXI）
- DDR/存储接口验证
- 低功耗验证
- UVM 验证方法论

### 5. test_trigger.sh — 技能触发条件

验证 SKILL.md 中定义的触发词（triggers）是否：
- 覆盖主要功能场景
- 足够具体以避免误触发
- 数量合理

### 6. test_sensitive_info.sh — 敏感信息扫描

扫描所有文档文件，检测并报告：
- 硬编码的密钥、Token、密码
- 内部 IP 地址或主机名
- 其他可能泄露的敏感信息

## 六、评分标准

- 每项测试满分 **100 分**
- 总分 = 加权平均：

| 测试项 | 权重 |
|--------|------|
| 内容覆盖率 | 40% |
| 代码示例有效性 | 25% |
| SKILL.md 格式 | 15% |
| references 完整性 | 10% |
| 技能触发条件 | 5% |
| 敏感信息扫描 | 5% |

- **交付线：75 分**
- 得分 ≥ 75：输出 `PASS`
- 得分 < 75：输出 `FAIL` 并列出问题

## 七、常见问题

### Q: 测试失败如何处理？

查看 `reports/final_report.md` 中的得分表，定位低分项目。打开对应的 `reports/test_*.log` 文件查看详细失败原因，逐项修复后重新运行 `bash run_tests.sh`。

### Q: 如何单独运行某个测试？

```bash
# 例如单独运行格式检查
bash /root/.openclaw/workspace/dv_skills/test_env/test_skill_format.sh

# 单独运行覆盖率测试
bash /root/.openclaw/workspace/dv_skills/test_env/test_coverage.sh
```

### Q: 报告在哪里查看？

- **最终报告**：`test_env/reports/final_report.md`
- **详细日志**：`test_env/reports/test_*.log`（每个测试项一个文件）
