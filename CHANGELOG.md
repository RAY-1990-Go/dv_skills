# Changelog

本文件记录 dv_skills 的内容变更；版本号同步维护在 `SKILL.md` 的 front matter。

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
