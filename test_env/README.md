# DV Skills 质量检查

## 一、设计原则

- **路径全部相对脚本**：仓库放在任何目录、任何系统都能跑，不再依赖 `/root/.openclaw/...`
- **检查项要么通过、要么失败**：不使用"起始 100 分逐项扣分"的写法，也不存在 `exit 0` 掩盖失败
- **失败即非零退出**：可接 CI；`run_tests.sh` 汇总所有套件，任一失败返回 1
- **只依赖 bash + python3**（脚本会自动回退到 `python`；Windows 用 Git Bash 亦可）

## 二、快速开始

```bash
bash test_env/run_tests.sh
```

输出两个层面：

- 终端：逐条 `[PASS]/[FAIL]`、套件汇总、总分（通过率）、失败清单
- 文件：`test_env/reports/final_report.md` 与各套件 `reports/test_*.log`

## 三、检查项

| 套件 | 检查内容 |
|------|----------|
| `test_skill_format.sh` | front matter（name/description/version）、name 与目录一致、description 长度与触发场景数、SKILL.md 索引与 references 双向一致、代码围栏成对、文档内无硬编码绝对路径 |
| `test_references.sh` | 文档数量与非空、H1 标题、**每个 `property` 必须有 `assert`/`assume`**、TOC 锚点有效性、二级标题唯一性、UTF-8 与西里尔乱码检测 |
| `test_code_examples.sh` | module/class/function/task 配对、**类作用域内禁止 `always`**、SV 代码块内禁止混入 Markdown 表格、历史错误模式回归（恒真断言、伪 API、伪 UPF、`$past` in coverpoint、中文标识符等） |
| `test_coverage.sh` | 17 个主题必须落在对应文档且关键词齐全、文档具备目录/概述结构、单篇 >= 200 行 |
| `test_trigger.sh` | description 触发场景数、领域与技术名词、无厂商锁定、能力边界与 Execution Flow 存在 |
| `test_sensitive_info.sh` | 绝对路径、内网 IP、密钥/Token、内部与版权标记、行首来源标注 |
| `test_package.sh` | `dv_skills.skill` 与仓库逐文件一致、无缺失条目、无嵌套 `.skill`、不含 `test_env/` |

## 四、退出码

| 码 | 含义 |
|----|------|
| 0 | 全部检查通过 |
| 1 | 存在失败检查项（详见 `FAILED CHECKS` 与 `reports/` 日志） |

## 五、扩展方式

新增检查时：

1. 在对应脚本里用 `check "检查项" $? "失败说明"` 追加一条
2. 需要复杂解析（正则、块结构、UTF-8）时，用内嵌 python heredoc，通过退出码交给 `check`
3. 新增独立套件时，在 `run_tests.sh` 的 `SUITES` 数组里加一行 `"脚本名|说明"`

## 六、打包

```bash
python3 test_env/build_package.py   # Windows 下为 python
```

生成根目录 `dv_skills.skill`（zip），包含 `SKILL.md`、`README.md`、`references/*.md`、`test/*.md`，不包含 `test_env/` 与包自身。
