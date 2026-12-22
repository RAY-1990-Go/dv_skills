# Scoreboard 与 Reference Model 设计

> 适用范围：UVM 环境中的数据/结果比对（scoreboard、reference model、checker 分工）
> 约定：示例基于 UVM 1.2 / IEEE 1800.2，不使用已废弃的 `uvm_do` 宏

## 目录

1. [职责划分](#1-职责划分)
2. [三种比对架构](#2-三种比对架构)
3. [最小可用 scoreboard](#3-最小可用-scoreboard)
4. [乱序比对](#4-乱序比对)
5. [Reference model 的三层选择](#5-reference-model-的三层选择)
6. [DPI-C 接入参考模型](#6-dpi-c-接入参考模型)
7. [错误响应、背压与多通道](#7-错误响应背压与多通道)
8. [常见错误写法](#8-常见错误写法)
9. [调试与定位](#9-调试与定位)
10. [检查清单](#10-检查清单)

---

## 1. 职责划分

| 角色 | 回答的问题 | 不该做的事 |
|------|-----------|-----------|
| Driver | 激励怎么打到总线上 | 不判断结果 |
| Monitor | 总线上实际发生了什么 | 不做期望值计算 |
| Reference model | 按规格应当发生什么 | 不直接读 DUT 内部信号（除白盒场景） |
| Scoreboard | 期望与实际是否一致、何时不一致 | 不生成激励 |
| Assertion / checker | 单周期/局部时序是否合法 | 不做跨事务比对 |

> 判断标准：能写成"同一拍内可判定"的规则放断言；需要跨事务、跨通道对齐的放 scoreboard。

**一道硬性约束**：reference model 的输入只能来自 monitor 采到的激励（或 sequence 的事务副本），**不能从 DUT 输出反推期望值**，否则比对永远通过。

---

## 2. 三种比对架构

| 架构 | 适用场景 | 实现要点 | 风险 |
|------|---------|---------|------|
| 按序比对 | 单通道、响应保序 | 两条队列 FIFO 逐项比 | 一旦丢一个事务，后面全部错位 |
| 按 key 比对 | 多 ID/多 outstanding | `addr/id` 作索引，队列按 key 分桶 | key 设计错会把不同事务配对 |
| 算法级比对 | 有独立参考算法（如 CRC、加解密） | `uvm_algorithmic_comparator` + transformer | 转换函数本身错则比对失真 |

UVM 自带组件：

- `uvm_in_order_comparator #(T, COMP, CONVERT)`：先入先出逐项比，适合单通道
- `uvm_algorithmic_comparator #(BEFORE, AFTER, TRANSFORMER)`：实际事务先经 transformer 再与期望比

两者都要求**两个输入流数量一致**，否则需要在 `check_phase` 里显式检查残留。

---

## 3. 最小可用 scoreboard

```systemverilog
class rd_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(rd_scoreboard)

    uvm_analysis_imp_exp #(rd_txn, rd_scoreboard) exp_imp;
    uvm_analysis_imp_act #(rd_txn, rd_scoreboard) act_imp;

    rd_txn exp_q[$];
    int    m_match;
    int    m_mismatch;
    int    m_orphan_act;      // 只有实际、没有期望

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        exp_imp = new("exp_imp", this);
        act_imp = new("act_imp", this);
    endfunction

    // 期望流：由 reference model 产生
    virtual function void write_exp(rd_txn t);
        exp_q.push_back(t);
    endfunction

    // 实际流：由 monitor 产生
    virtual function void write_act(rd_txn t);
        rd_txn e;
        if (exp_q.size() == 0) begin
            m_orphan_act++;
            `uvm_error("SB_ORPHAN", $sformatf("实际事务无期望: addr=0x%0h", t.addr))
            return;
        end
        e = exp_q.pop_front();
        if (e.addr !== t.addr || e.data !== t.data) begin
            m_mismatch++;
            `uvm_error("SB_MISMATCH",
                $sformatf("不一致: exp addr=0x%0h data=0x%0h / act addr=0x%0h data=0x%0h",
                          e.addr, e.data, t.addr, t.data))
        end else begin
            m_match++;
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        if (exp_q.size() != 0)
            `uvm_error("SB_LEFT", $sformatf("期望事务剩余 %0d 条未比对", exp_q.size()))
        `uvm_info("SB_STAT",
            $sformatf("match=%0d mismatch=%0d orphan=%0d left=%0d",
                      m_match, m_mismatch, m_orphan_act, exp_q.size()), UVM_LOW)
    endfunction
endclass
```

要点：

- **两条 imp 分属不同端口**，不要把期望和实际接到同一个 analysis port
- `check_phase` 必须查残留，否则"少比对"会被当成通过
- 比对失败用 `uvm_error` 计数，让回归脚本能靠 UVM_ERROR 数量判定失败

---

## 4. 乱序比对

多 outstanding 的总线（AXI、DDR）响应顺序不保证，必须按 key 匹配：

```systemverilog
class axi_rd_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(axi_rd_scoreboard)

    // 以 ID 为桶，每桶内按到达顺序排队
    axi_txn exp_q[bit[3:0]][$];

    uvm_analysis_imp_exp #(axi_txn, axi_rd_scoreboard) exp_imp;
    uvm_analysis_imp_act #(axi_txn, axi_rd_scoreboard) act_imp;

    int m_mismatch;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        exp_imp = new("exp_imp", this);
        act_imp = new("act_imp", this);
    endfunction

    virtual function void write_exp(axi_txn t);
        exp_q[t.id].push_back(t);
    endfunction

    virtual function void write_act(axi_txn t);
        axi_txn e;
        if (!exp_q.exists(t.id) || exp_q[t.id].size() == 0) begin
            `uvm_error("SB_ORPHAN", $sformatf("ID=%0d 无期望响应", t.id))
            return;
        end
        e = exp_q[t.id].pop_front();
        if (e.data != t.data || e.resp != t.resp) begin
            m_mismatch++;
            `uvm_error("SB_MISMATCH", $sformatf("ID=%0d exp=0x%0h/%0d act=0x%0h/%0d",
                       t.id, e.data, e.resp, t.data, t.resp))
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        foreach (exp_q[id]) begin
            if (exp_q[id].size() != 0)
                `uvm_error("SB_LEFT", $sformatf("ID=%0d 剩余 %0d 条", id, exp_q[id].size()))
        end
    endfunction
endclass
```

key 的选取原则：

- 用**能唯一标识一次事务**的字段：AXI 的 `id`、DDR 的 `bank+row+col`、DMA 的 `channel+desc_id`
- 同一 ID 内若允许乱序（AXI 同 ID 必须保序），才可用"每 ID 单槽"而不是队列
- 不要用 `data` 做 key——那等于用结果匹配结果

---

## 5. Reference model 的三层选择

| 层次 | 实现方式 | 精度 | 建立成本 | 适用 |
|------|---------|------|---------|------|
| 事务级 | 纯 SV 行为模型 | 事务边界一致，周期不精确 | 低 | 首选，覆盖绝大多数功能点 |
| 周期级 | C/C++ 模型 + DPI-C | 周期精确 | 高 | 性能/时序敏感、算法复杂（CRC、压缩、加解密） |
| 迭代式 | 先 pass-through（期望=实际），随功能扩展逐步收紧 | 由粗到细 | 最低 | 环境先行、功能逐步加码 |

**推荐路径**：先用事务级模型 + 部分 pass-through 让环境跑通，再按功能点逐个替换成真实算法，最后用覆盖率确认没有"永远不比对"的路径。

一个事务级参考模型示例：

```systemverilog
class alu_ref_model extends uvm_component;
    `uvm_component_utils(alu_ref_model)

    uvm_analysis_imp_in  #(alu_txn, alu_ref_model) in_imp;
    uvm_analysis_port    #(alu_txn) out_ap;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        in_imp = new("in_imp", this);
        out_ap = new("out_ap", this);
    endfunction

    virtual function void write_in(alu_txn t);
        alu_txn e = alu_txn::type_id::create("e");
        e.copy(t);
        case (t.op)
            OP_ADD: e.result = t.a + t.b;
            OP_SUB: e.result = t.a - t.b;
            OP_AND: e.result = t.a & t.b;
            default: e.result = 'x;   // 未定义操作：期望值置 X，便于暴露
        endcase
        out_ap.write(e);
    endfunction
endclass
```

注意 `default: e.result = 'x`——未建模的操作必须以 X 暴露，不能静默给 0。

---

## 6. DPI-C 接入参考模型

```systemverilog
// 1) 声明：模型句柄 + 接口函数
import "DPI-C" function chandle rm_create(int cfg_mode);
import "DPI-C" function void    rm_destroy(chandle h);
import "DPI-C" function int     rm_step(chandle h, int op, int a, int b, output int result);

class c_model_wrapper;
    chandle h;
    int     rc;

    function new(int mode = 0);
        h = rm_create(mode);
        if (h == null) `uvm_fatal("DPI", "参考模型创建失败")
    endfunction

    function int step(int op, int a, int b, output int result);
        rc = rm_step(h, op, a, b, result);
        return rc;   // 0=成功，非 0=模型内部错误
    endfunction

    function void close();
        if (h != null) begin
            rm_destroy(h);
            h = null;
        end
    endfunction
endclass
```

接入要点：

- 模型有状态时，**每个 test 重新 create**，避免上一个用例的残余状态
- 在 `final_phase` 或 `end_of_elaboration_phase` 里 `rm_destroy`，防止 C 侧内存泄漏
- 模型返回错误码时必须 `uvm_error`，不要只打印
- 编译时链接：VCS 用 `-sv_lib ./dpi/librefmodel`，Questa 用 `-sv_lib librefmodel`
- 跨语言比对失败时先确认**字节序与位宽截断**，这两类问题占 DPI 问题的多数

---

## 7. 错误响应、背压与多通道

- **错误响应**：期望侧要显式建模 `resp=SLVERR/DECERR`，不能只比 data；否则 DUT 返回错误码时 scoreboard 会漏判
- **背压**：`ready` 拉低不应产生新事务；若 monitor 在 `valid&&ready` 才采样，天然规避
- **多通道**：读写共用地址空间时，读写 scoreboard 必须共享同一份存储模型（memory model），否则"写后读"一致性测不出来
- **乱序与超时**：为每个 outstanding 事务记时间戳，超过阈值仍未响应时报警（不要只靠全局 timeout）

共享存储模型的正确做法：

```systemverilog
// 期望侧维护一份理想存储，读写都走它
bit [63:0] ref_mem[bit[31:0]];

function void write_exp(wr_txn t);
    foreach (t.data[i]) ref_mem[t.addr + i*8] = t.data[i];
    exp_q.push_back(t);
endfunction

function void read_exp(rd_txn t);
    rd_txn e = rd_txn::type_id::create("e");
    e.copy(t);
    if (!ref_mem.exists(t.addr)) e.data = 'x;   // 未初始化地址必须为 X，不能默认为 0
    else                        e.data = ref_mem[t.addr];
    exp_q.push_back(e);
endfunction
```

未初始化地址返回 X 而不是 0，是能抓出"读未写地址"类 bug 的关键细节。

---

## 8. 常见错误写法

| 错误写法 | 后果 | 正确做法 |
|---------|------|---------|
| 期望值取自 DUT 输出 | 比对恒通过 | 期望只能来自激励/参考模型 |
| 只用 `uvm_in_order_comparator` 比 AXI | 乱序响应必然误报 | 按 ID 分桶比对 |
| 不查 `check_phase` 残留 | 少比对被当成通过 | 检查队列为空、统计匹配数 |
| 比对失败只 `uvm_info` | 回归仍判 PASS | 用 `uvm_error`，让 UVM_ERROR 计数生效 |
| 只比第一个 beat | 突发后段错误漏检 | 逐 beat 或整包比对 |
| 忽略 `resp` 字段 | 错误响应漏检 | 期望侧显式建模 resp |
| 参考模型单例跨 test 复用 | 用例间状态污染 | 每 test 重新 create |
| 未初始化内存读返回 0 | 掩盖 X 传播问题 | 返回 `'x` |
| scoreboard 里读 DUT 层次化信号 | 白盒耦合、移植性差 | 只吃 monitor 事务 |

---

## 9. 调试与定位

出现不一致时按这个顺序查：

1. **先看事务内容**：打印期望/实际的完整字段，确认不是采样点差异（如 `last` 标志、`resp`）
2. **再看时序**：把该时刻的波形时间戳打出来，直接跳波形
3. **再看配对**：key 是否重复/缺失，是否把两个同 ID 事务错配
4. **最后怀疑模型**：用一个已知正确的定向用例单独验证 reference model

推荐的统计输出（每个用例结束都打印）：

```text
SB_STAT: match=1024 mismatch=0 orphan=0 left=0
```

四项里任何一项异常，先修环境再谈 DUT bug。

---

## 10. 检查清单

**架构**

- [ ] 期望流与实际流使用独立 analysis imp
- [ ] reference model 输入只来自激励/monitor，不读 DUT 输出
- [ ] 读写共享同一份存储模型（一致性场景）
- [ ] 未初始化地址期望值为 X

**实现**

- [ ] `check_phase` 检查残留队列与匹配计数
- [ ] 比对失败用 `uvm_error`，并有唯一错误 ID
- [ ] 乱序场景按能唯一标识事务的 key 分桶
- [ ] 错误响应（SLVERR/DECERR）已建模
- [ ] 突发逐 beat 或整包比对，不只比首拍

**模型**

- [ ] 未定义操作返回 X 而非 0
- [ ] DPI 模型每 test 重新创建、结束时释放
- [ ] DPI 返回非 0 时 `uvm_error`
- [ ] 位宽截断与字节序已确认

**收敛**

- [ ] 覆盖模型包含"比对执行次数"（防止某些路径从未比对）
- [ ] 每个功能点都有对应用例能触发比对
- [ ] 用定向用例验证过 reference model 自身正确性
