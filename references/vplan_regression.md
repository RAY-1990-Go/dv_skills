# 验证计划（vplan）与回归体系

> 适用范围：从 spec 到测试点、从覆盖率到 sign-off 的闭环，以及可重复的回归基础设施
> 约定：命令行示例以 VCS / Questa 为主，覆盖率流程与 `eda_tool_guide.md` 保持一致

## 目录

1. [为什么需要 vplan](#1-为什么需要-vplan)
2. [四层映射模型](#2-四层映射模型)
3. [vplan 表格模板](#3-vplan-表格模板)
4. [测试点拆解方法](#4-测试点拆解方法)
5. [覆盖率追踪与 waiver](#5-覆盖率追踪与-waiver)
6. [回归目录结构](#6-回归目录结构)
7. [Makefile 模板](#7-makefile-模板)
8. [失败判定与日志规范](#8-失败判定与日志规范)
9. [回归汇总与 sign-off](#9-回归汇总与-sign-off)
10. [常见反模式](#10-常见反模式)
11. [检查清单](#11-检查清单)

---

## 1. 为什么需要 vplan

没有 vplan 时常见的三个症状：

- **覆盖率漂亮但功能没测**：行覆盖 98%，而"错误注入""背压""跨时钟域边界"从未执行
- **spec 变更无法追踪**：需求改了三版，无法回答"这条新需求谁覆盖、哪个用例验证"
- **评审没有依据**：测试点全凭个人经验，遗漏靠事后想起来

vplan 的唯一目的是：**每一条需求都能追到测试点，每个测试点都能追到用例和覆盖 bin，每个 bin 都有状态**。

---

## 2. 四层映射模型

```text
特性（spec 条款）
   └── 测试点（要验证什么行为）
          └── 用例（用什么激励触发）
                 └── 覆盖 bin（怎么证明跑到了）
```

| 层 | 数量级 | 载体 | 谁维护 |
|----|-------|------|--------|
| 特性 | 10 ~ 50 | 需求文档、spec 条款号 | 设计/系统 |
| 测试点 | 100 ~ 500 | vplan 表 | 验证 |
| 用例 | 50 ~ 300 | test 类 / sequence | 验证 |
| 覆盖 bin | 200 ~ 2000 | covergroup / SVA cover | 验证 |

规则：

- 一个测试点对应**至少一个**用例，一个用例可覆盖多个测试点
- 一个测试点必须有可判定的**检查点**（断言、scoreboard 比对、或显式 read-back）
- 测试点没有覆盖 bin 时，只能靠"人记得跑过"，等于没有证据

---

## 3. vplan 表格模板

| ID | 层级 | 特性/需求 | 测试点 | 激励 | 检查点 | 覆盖 bin | 状态 |
|----|------|----------|--------|------|--------|---------|------|
| VP-001 | BT | 寄存器 R/W | 所有可写字段写后读回一致 | 后门写 + 前门读 | RAL mirror 比对 | `cg_reg.rw_all` | 关闭 |
| VP-002 | BT | 寄存器 RO | RO 字段写操作被忽略 | 前门写 1/0 | 读回值不变 | `cg_reg.ro_ign` | 关闭 |
| VP-003 | IT | AXI 读通道 | 不同 ID 响应乱序返回仍正确 | 4 个 ID 交叉 outstanding | scoreboard 按 ID 比对 | `cg_axi.rd_ooo` | 开发中 |
| VP-004 | IT | AXI 背压 | RVALID 拉高后 RREADY 持续为低 | 强制 backpressure ≥ 32 拍 | `rvalid` 保持不撤销 | `cg_axi.stall_long` | 未开始 |
| VP-005 | ST | CDC 握手 | 跨时钟域请求不丢失、不重复 | 两侧时钟比 1:3 / 3:1 切换 | 计数比对 + 无亚稳态传播 | `cg_cdc.hs_ratio` | 关闭 |
| VP-006 | ST | 低功耗唤醒 | 睡眠中断后 200ns 内恢复响应 | PSM 进入 RET + 唤醒事件 | 响应延迟断言 | `cg_lp.wake_lat` | 开发中 |

状态取值固定四种，不允许自定义：`未开始` / `开发中` / `关闭` / `挂起(带原因)`。

细化建议：

- 每条 vplan 行都写**层级**（ST/IT/BT/UT），评审时按层看颗粒度是否匹配
- 检查点必须写成**可判定**的句子：不写"验证功能正确"，写"读回值等于写入值且 `SLVERR=0`"

---

## 4. 测试点拆解方法

对每个特性，用下面六类问题逐条过一遍，基本不漏：

| 类别 | 提问方式 | 典型测试点 |
|------|---------|-----------|
| 等价类 | 输入有哪些合法取值区间？ | 每种区间各取代表值 |
| 边界 | 最大/最小/0/满/空/跨页？ | 4KB 边界、突发最大长度、FIFO 满空 |
| 异常 | 非法组合、错误响应、超时？ | DECERR、非法长度、地址未对齐 |
| 并发 | 多通道/多 outstanding/同时读写？ | 同 ID 背靠背、读写交错、不同 ID 乱序 |
| 控制 | 复位、使能、时钟门控、低功耗切换？ | 运行中软复位、门控进出、睡眠唤醒 |
| 时序 | 背压、延迟、吞吐？ | 长背压、零延迟响应、带宽上限 |

分层颗粒度：

- **UT**：单模块、单功能点、可穷举；关注边界与状态机全迁移
- **BT**：模块接口协议；关注握手、错误响应、寄存器语义
- **IT**：多模块交互；关注数据一致性、跨模块背压、共享资源冲突
- **ST**：系统场景；关注启动流程、低功耗、性能与真实业务序列

---

## 5. 覆盖率追踪与 waiver

三类覆盖率都要有，且不能互相替代：

| 类型 | 证明什么 | 工具来源 | 典型目标 |
|------|---------|---------|---------|
| 代码覆盖 | 代码被执行过 | `-cm line+cond+fsm+toggle` | 行 >95%、条件 >90%、FSM 100% |
| 功能覆盖 | 功能场景被组合到 | covergroup | 关键 bin 100% |
| 断言覆盖 | 检查器真的被触发过 | SVA `cover property` | 每个断言至少命中一次 |

> 覆盖率目标必须写清适用范围（IP 级/SoC 级、是否含 waiver），否则"95%"只是个口号。

追踪方式：

- 每次回归后把 `urg` 报告的关键数字抓进汇总 CSV：`date, test, line, cond, fsm, toggle, func_bin_hit`
- 画收敛曲线看**趋势**：连续两轮无增长就必须解释原因（用例不够 / 激励约束过紧 / bin 定义错）
- 未覆盖 bin 必须二选一：补用例，或提 waiver

waiver 的最小要求：

| 字段 | 说明 |
|------|------|
| bin / 代码行 | 精确到具体 bin 或文件行 |
| 理由 | 不可达 / 架构保证 / 工具误报（不能写"暂不覆盖"） |
| 批准人 | 模块负责人 |
| 复核点 | 下次里程碑必须复核，不能永久免责 |

---

## 6. 回归目录结构

```text
sim/
├── Makefile                # 编译/运行/回归入口
├── filelist.f              # RTL + TB 文件列表
├── tb/
│   ├── env/                # agent / scoreboard / refmodel
│   ├── tests/              # uvm_test
│   └── seq/                # sequence
├── scripts/
│   ├── run_one.sh          # 单用例执行 + 判定
│   └── summarize.py        # 汇总 csv / markdown
├── vplan/
│   └── vplan.csv           # 与第 3 节表格同构
└── out/
    ├── build/              # 编译产物
    ├── logs/<test>_<seed>.log
    └── cov/                # 覆盖率 vdb
```

要点：

- 日志名必须带 **test 名 + seed**，否则失败无法复现
- 覆盖率目录与日志目录分离，回归结束后统一 merge
- `vplan.csv` 与代码同仓库管理，评审看 diff 就能看出测试点增删

---

## 7. Makefile 模板

> Makefile 的缩进必须是 Tab，复制时注意编辑器不要转空格。

```makefile
SIM        ?= vcs
TEST       ?= smoke_test
SEED       ?= 1
VERB       ?= UVM_LOW
OUT        := out
LOG        := $(OUT)/logs/$(TEST)_$(SEED).log
COV_DIR    := $(OUT)/cov
FILELIST   := filelist.f

.PHONY: all compile run regress cov clean

all: compile

compile:
	@mkdir -p $(OUT)/build $(OUT)/logs $(COV_DIR)
	$(SIM) -sverilog -ntb_opts uvm-1.2 -full64 \
	    -f $(FILELIST) \
	    -cm line+cond+fsm+toggle+assert -cm_dir $(COV_DIR) \
	    -l $(OUT)/build/compile.log \
	    -o $(OUT)/build/simv

run: compile
	$(OUT)/build/simv +UVM_TESTNAME=$(TEST) +ntb_random_seed=$(SEED) \
	    +UVM_VERBOSITY=$(VERB) \
	    -cm line+cond+fsm+toggle -cm_dir $(COV_DIR) -cm_name $(TEST)_$(SEED) \
	    -l $(LOG)

# 失败即停：任何一个用例失败，make 返回非零
regress: compile
	@set -e; for t in $$(cat tests.list); do \
	    echo "=== $$t ==="; \
	    bash scripts/run_one.sh $$t $$(date +%s) || exit 1; \
	done

# 合并覆盖率（输入是 vdb 目录）
cov:
	urg -dir $(COV_DIR)/*.vdb -dbname merged -report $(OUT)/cov_report

clean:
	rm -rf $(OUT)
```

并行回归（多核机器）：

```bash
# 4 路并行，每个用例独立 seed 与日志
cat tests.list | xargs -P 4 -I {} bash scripts/run_one.sh {} $(date +%s)
```

并行时注意：**每个用例的 `-cm_name` 必须唯一**，否则覆盖率文件互相覆盖。

---

## 8. 失败判定与日志规范

判定优先级（从高到低）：

```text
编译失败 > UVM_FATAL > UVM_ERROR > 超时 > 比对/断言失败 > 正常结束但覆盖率为 0
```

单用例执行脚本示例：

```bash
#!/usr/bin/env bash
# run_one.sh <test_name> <seed>
set -u
TEST=${1:?用法: run_one.sh <test> <seed>}
SEED=${2:?用法: run_one.sh <test> <seed>}
LOG="out/logs/${TEST}_${SEED}.log"
TIMEOUT=${TIMEOUT:-1800}

mkdir -p out/logs
timeout ${TIMEOUT} ./out/build/simv \
    +UVM_TESTNAME=${TEST} +ntb_random_seed=${SEED} \
    -cm line+cond+fsm+toggle -cm_dir out/cov -cm_name "${TEST}_${SEED}" \
    -l "${LOG}"
rc=$?

# 1) 超时单独区分，避免把挂死当成"跑完了"
if [ ${rc} -eq 124 ]; then
    echo "FAIL ${TEST} seed=${SEED} reason=TIMEOUT(>${TIMEOUT}s)"
    exit 2
fi

# 2) UVM 错误计数（Questa 会加 "UVM_ERROR :" 前缀，需兼容两种输出）
ERRS=$(grep -cE '^[[:space:]]*(UVM_ERROR|UVM_FATAL)[[:space:]]*(:|@)' "${LOG}" || true)
if [ "${ERRS}" -ne 0 ]; then
    echo "FAIL ${TEST} seed=${SEED} reason=UVM_ERROR(${ERRS})"
    grep -nE 'UVM_(ERROR|FATAL)' "${LOG}" | head -5
    exit 1
fi

if [ ${rc} -ne 0 ]; then
    echo "FAIL ${TEST} seed=${SEED} reason=SIM_EXIT(${rc})"
    exit 1
fi

echo "PASS ${TEST} seed=${SEED}"
```

日志规范：

- 文件名：`<test>_<seed>.log`，失败时直接把 seed 贴进 bug 单
- 首行记录完整命令行 + plusargs + 工具版本
- 每次运行都打印 `UVM_ERROR` 计数与 `SB_STAT` 统计，便于 grep

失败分类（汇总时必填一列）：

| 类别 | 典型现象 | 首查方向 |
|------|---------|---------|
| 编译错 | `Error-[...]` | 文件列表、include 顺序、宏定义 |
| 超时 | 无 UVM 结束打印 | objection 未 drop、时钟未启动、死锁 |
| 断言失败 | `Assertion failed` | 协议时序、复位释放时机 |
| 比对失败 | `SB_MISMATCH` | 参考模型、采样点、key 配对 |
| 环境错 | `UVM_FATAL` + 配置打印 | config_db 路径、虚接口绑定 |
| 覆盖率异常 | 覆盖率为 0 | `-cm_name` 冲突、vdb 路径 |

---

## 9. 回归汇总与 sign-off

每轮回归用统一汇总表：

| 日期 | 版本 | 用例总数 | PASS | FAIL | 超时 | 行覆盖 | 条件覆盖 | 功能 bin | 结论 |
|------|------|---------|------|------|------|--------|---------|---------|------|
| 12-20 | r123 | 180 | 176 | 3 | 1 | 94.1% | 89.3% | 412/430 | 不通过 |
| 12-21 | r124 | 182 | 182 | 0 | 0 | 95.2% | 90.6% | 428/430 | 通过 |

sign-off 最小条件（缺一条都不能签）：

- [ ] vplan 所有测试点状态为"关闭"或"挂起(带批准原因)"
- [ ] 功能覆盖关键 bin 100%，其余有 waiver
- [ ] 断言零失败，且每条断言至少被覆盖一次
- [ ] 最近一轮全量回归零 FAIL、零超时
- [ ] 已知 bug 都有跟踪单号与规避说明
- [ ] 覆盖率目标写明适用范围与 waiver 清单

---

## 10. 常见反模式

| 反模式 | 为什么有害 | 正确做法 |
|--------|-----------|---------|
| 只跑固定 seed | 随机盲区永远不暴露 | 每轮换 seed，失败 seed 归档 |
| 失败只看日志最后几行 | 首个错误被后续级联淹没 | 取第一个 `UVM_ERROR/FATAL` |
| 用 timeout 当"跑完" | 挂死被算成通过 | 超时单独计数并判 FAIL |
| 覆盖率只报一个总数 | 掩盖关键 bin 缺口 | 分代码/功能/断言三类汇报 |
| bin 未命中就提 waiver | 等于放弃验证 | 先补用例，不可达才 waiver |
| 回归跑完不归档 seed | 无法复现 | 日志名带 seed，失败必存 |
| vplan 与代码分离维护 | 很快过期失效 | vplan 与 TB 同仓库、同评审 |
| 并行回归共用 `-cm_name` | 覆盖率互相覆盖 | 每用例唯一命名 |

---

## 11. 检查清单

**vplan**

- [ ] 每条需求都有 vplan 行，且写明 spec 条款
- [ ] 每个测试点都有可判定的检查点
- [ ] 每个测试点至少一个用例，且标明层级（ST/IT/BT/UT）
- [ ] 状态只用四种固定取值，挂起必须写原因

**覆盖率**

- [ ] 代码、功能、断言三类都收集
- [ ] 关键 bin 有对应 covergroup/SVA cover
- [ ] waiver 有理由、批准人、复核点
- [ ] 连续两轮无增长时有书面解释

**回归**

- [ ] 一条命令能跑全量，失败即非零退出
- [ ] 日志名含 test 与 seed
- [ ] 超时与 UVM_ERROR 分开判定
- [ ] 每轮输出汇总表（通过数、失败分类、覆盖率）
- [ ] 失败用例能凭日志名一条命令复现

**sign-off**

- [ ] 全量回归零 FAIL、零超时
- [ ] 断言零失败
- [ ] 已知 bug 有跟踪单
- [ ] 覆盖率目标与 waiver 清单随报告归档
