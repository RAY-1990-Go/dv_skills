# SVA 断言基础与进阶

> 适用范围：RTL 功能验证中的断言编写，同一份属性既用于仿真（`assert`）也用于形式验证
> 约定：语法遵循 IEEE 1800（SystemVerilog）SVA 子集；示例以 VCS / Questa 均支持的写法为准；断言是 CDC、协议验证、形式验证共同依赖的底层能力

## 目录

1. [断言的价值与分类](#1-断言的价值与分类)
2. [并发断言的采样机制](#2-并发断言的采样机制)
3. [implication 运算符](#3-implication-运算符)
4. [时序窗口与重复运算符](#4-时序窗口与重复运算符)
5. [常用系统函数](#5-常用系统函数)
6. [局部变量与序列组合](#6-局部变量与序列组合)
7. [bind 绑定与断言复用](#7-bind-绑定与断言复用)
8. [常用断言模板](#8-常用断言模板)
9. [常见错误写法](#9-常见错误写法)
10. [检查清单](#10-检查清单)

---

## 1. 断言的价值与分类

断言是"写在 RTL 旁边的规格说明"，比纯随机激励 + scoreboard 更早、更精确地定位 bug。分类：

| 类型 | 写法 | 求值时机 | 典型用途 |
|------|------|---------|---------|
| 立即断言 | `assert (expr)` | 过程语句执行点（非时钟） | 白盒检查、function/task 内参数校验 |
| 延迟立即断言 | `assert #0 (expr)` | 当前时间片结束 | checker / final 阶段做"结果快照"检查 |
| 并发断言 | `assert property (@(posedge clk) ...)` | 每个时钟沿的 preponed 采样 | 时序协议、握手、跨拍行为 |

立即断言示例（过程内用）：

```systemverilog
task write_reg(bit [7:0] addr, bit [31:0] data);
    assert (addr < 8'h20) else $error("addr %h 越界", addr);
    reg_model[addr] = data;
endtask
```

> 立即断言随执行流求值，只执行一次；并发断言在时钟沿"持续监视"，是被验证逻辑的常驻看门狗。功能验证中真正价值大的是并发断言。

---

## 2. 并发断言的采样机制

并发断言在每个时钟沿的 **preponed region** 采样信号，因此看到的是"边沿前一刻"的稳定值，与 RTL 的 `<=` 非阻塞赋值语义一致：

```systemverilog
// 采样的是 posedge clk 之前的 data 值
assert property (@(posedge clk) data == $past(data));
```

关键概念：

- **采样值（sampled value）**：用 `$sampled(data)` 显式取 preponed 值，默认即为此
- **时钟事件**：`@(posedge clk)`、`@(posedge clk iff en)`、`@(posedge clk disable iff (!rst_n))`
- **复位处理**：`disable iff` 在复位有效时整体关闭断言，避免复位期间误报

```systemverilog
property p_no_unknown;
  @(posedge clk) disable iff (!rst_n)
  !$isunknown(data);
endproperty
assert property (p_no_unknown);
```

> `disable iff` 与"把复位写进前件"不同：前者让断言在复位期间"不参与判断"（vacuous），后者可能产生大量失败。功能验证里优先用 `disable iff (!rst_n)`。

---

## 3. implication 运算符

implication 描述"前件成立时，后件必须成立"，是断言最常用的结构。前件不成立时判定为 **vacuous pass（空过）**，不算失败也不算真实通过，覆盖率里通常单列。

| 运算符 | 语义 | 等价写法 |
|--------|------|---------|
| `\|->` | 重叠蕴含：前件与后件同一拍开始 | `if (ante) check(conseq)` 同拍 |
| `\|=>` | 非重叠蕴含：后件下一拍开始 | `\|-> ##1` |

```systemverilog
// 请求拉高后，ack 必须在 1~3 拍内返回
property p_handshake;
  @(posedge clk) disable iff (!rst_n)
  req |-> ##[1:3] ack;
endproperty
assert property (p_handshake);

// 写使能当拍，下一拍数据必须有效（非重叠）
property p_wvalid_next;
  @(posedge clk) disable iff (!rst_n)
  wr_en |=> valid;
endproperty
assert property (p_wvalid_next);
```

> 判断"前件是否成立"同样基于采样值；`|->` 与 `|=>` 只差一拍，别混用——手写握手协议时先画时序图再定用哪个。

---

## 4. 时序窗口与重复运算符

| 运算符 | 含义 | 例 |
|--------|------|-----|
| `##n` | 延迟 n 个时钟沿 | `a ##2 b` |
| `##[n:m]` | 延迟 n~m 拍 | `a ##[1:4] b` |
| `[*n]` | 连续重复恰好 n 次 | `a[*4]` |
| `[*n:m]` | 连续重复 n~m 次 | `burst[*2:8]` |
| `[->m]` | 非连续重复（goto）：第 m 次出现 | `en[->3] ##1 done` |
| `[=m]` | 非连续重复：第 m 次之后的任意点 | `en[=3] ##1 done` |

```systemverilog
// 连续 4 拍 valid 拉高，且第 4 拍后 ready 必须响应
property p_burst;
  @(posedge clk) disable iff (!rst_n)
  valid[*4] |-> ##[1:2] ready;
endproperty
assert property (p_burst);

// goto：en 第 3 次出现后一拍，done 必须拉高
property p_goto_done;
  @(posedge clk) disable iff (!rst_n)
  en[->3] |-> ##1 done;
endproperty
assert property (p_goto_done);
```

> `[->m]` 强调"恰好到第 m 次就结束匹配"，`[=m]` 允许之后继续有其他值；写总线 burst、握手计次时二者容易混淆，先用 `[->m]` 满足大多数场景。

---

## 5. 常用系统函数

| 函数 | 作用 |
|------|------|
| `$rose(expr)` | 采样值从 0 变 1 的边沿 |
| `$fell(expr)` | 采样值从 1 变 0 的边沿 |
| `$stable(expr)` | 连续两拍采样值不变 |
| `$past(expr, n)` | n 拍前的采样值 |
| `$onehot(expr)` | 恰有一位为 1 |
| `$onehot0(expr)` | 至多一位为 1（含全 0） |
| `$countones(expr)` | 1 的个数 |
| `$isunknown(expr)` | 是否含 X/Z |

```systemverilog
// 状态机 one-hot 编码
property p_fsm_onehot;
  @(posedge clk) disable iff (!rst_n)
  $onehot(state);
endproperty
assert property (p_fsm_onehot);

// 握手后数据至少保持 2 拍稳定
property p_data_hold;
  @(posedge clk) disable iff (!rst_n)
  ($rose(valid) && ready) |-> $stable(data) && $stable(data ##1);
endproperty
assert property (p_data_hold);

// 计数递增校验
property p_cnt_inc;
  @(posedge clk) disable iff (!rst_n)
  (inc && !ovf) |-> (cnt == $past(cnt) + 1'b1);
endproperty
assert property (p_cnt_inc);
```

> `$past` 只能用在并发断言的时序上下文里，不能直接放进 `coverpoint` 表达式（曾导致历史 bug，见 `references/coverage_model_design.md`）。需要"历史值"的覆盖点，应在采样前用寄存器打拍。

---

## 6. 局部变量与序列组合

局部变量在匹配过程中传递数据，用于"后件依赖前件捕获值"的场景（如总线按 ID 比对）：

```systemverilog
// 记录请求的 ID，等对应响应返回时比对同一 ID
property p_resp_match_id;
  logic [3:0] id;
  @(posedge clk) disable iff (!rst_n)
  (req, id = req_id) |-> ##[1:8] (resp && (resp_id == id));
endproperty
assert property (p_resp_match_id);
```

序列组合：`seq1 and seq2`（同拍结束）、`seq1 or seq2`、`seq1 within seq2`（seq1 在 seq2 期间发生）、`matched`（引用已结束序列）：

```systemverilog
sequence s_req;
  req ##1 req_done;
endsequence

// 响应必须在 s_req 结束后的 3 拍内出现
property p_after_req;
  @(posedge clk) disable iff (!rst_n)
  s_req.matched |-> ##[1:3] resp;
endproperty
assert property (p_after_req);
```

> 局部变量默认在匹配失败时保留"上一次成功值"，正式写前先确认工具版本对 local variable 复位语义的支持；关键比对类断言建议配合仿真波形验证一次。

---

## 7. bind 绑定与断言复用

用 `bind` 把检查器挂到 DUT 上，做到"断言与设计分离、不改动 RTL"：

```systemverilog
// 检查器模块（独立文件）
module fifo_checker(input logic clk, rst_n, push, pop, full, empty);
  property p_no_overflow;
    @(posedge clk) disable iff (!rst_n)
    push |-> !full;
  endproperty
  assert property (p_no_overflow);

  property p_no_underflow;
    @(posedge clk) disable iff (!rst_n)
    pop |-> !empty;
  endproperty
  assert property (p_no_underflow);
endmodule

// 顶层绑定：把 fifo_checker 挂到 dut.u_fifo
bind dut.u_fifo fifo_checker chk(
    .clk(clk), .rst_n(rst_n), .push(push), .pop(pop),
    .full(full), .empty(empty)
);
```

> `bind` 让同一份断言库可复用到多个实例、多个项目；形式验证时也常直接对 `bind` 进来的属性做证明。注意被 `bind` 的信号要用层次路径，路径写错会导致断言静默失效。

---

## 8. 常用断言模板

```systemverilog
// 1) 互斥：两个 grant 不能同时为 1
property p_mutex;
  @(posedge clk) disable iff (!rst_n)
  !(grant_a && grant_b);
endproperty
assert property (p_mutex);

// 2) 无死锁（有界活性）：请求最终被响应
property p_liveness;
  @(posedge clk) disable iff (!rst_n)
  req |-> ##[1:64] ack;
endproperty
assert property (p_liveness);

// 3) 满/空不冲突
property p_no_full_empty;
  @(posedge clk) disable iff (!rst_n)
  !(full && empty);
endproperty
assert property (p_no_full_empty);

// 4) 数据复位后全零
property p_rst_zero;
  @(posedge clk) disable iff (!rst_n)
  $rose(rst_n) |-> (data == '0);
endproperty
assert property (p_rst_zero);

// 5) 无 X 传播到输出
property p_no_x;
  @(posedge clk)
  !$isunknown(data_out);
endproperty
assert property (p_no_x);
```

---

## 9. 常见错误写法

| 错误 | 后果 | 正确做法 |
|------|------|---------|
| 裸 `property` 不写 `assert` | 属性永不生效 | 每条 `property` 都配 `assert property` 断言 |
| 恒真断言 `(x \|\| 1)` | 永远通过，掩盖 bug | 前后件逻辑独立，禁止同义反复 |
| 复位写进前件而非 `disable iff` | 复位期间大量误报 | 用 `disable iff (!rst_n)` |
| 无时钟的并发断言 | 不采样、语义错 | 每条都写 `@(posedge clk)` |
| `$past` 放进 `coverpoint` | 覆盖点表达式非法 | 覆盖用寄存打拍，`$past` 只用于断言 |
| 用 `==` 比较含 X 的值 | X 判定为假，漏检 | 先 `$isunknown` 过滤 |

```systemverilog
// 错误示范：复位写进前件，导致复位期间每次都不成立
// property bad;
//   @(posedge clk) (rst_n && req) |-> ack;  // 复位期间 vacuous，且 rst_n=0 时无意义
// endproperty

// 正确：用 disable iff 关闭断言
property good;
  @(posedge clk) disable iff (!rst_n)
  req |-> ack;
endproperty
assert property (good);
```

---

## 10. 检查清单

**断言质量**

- [ ] 每条并发断言都有显式时钟事件
- [ ] 每条断言都有复位处理（`disable iff (!rst_n)`）
- [ ] 每条 `property` 都配了对应的 `assert property` 断言
- [ ] 无恒真/同义反复断言（前后件逻辑独立）
- [ ] 含 X/Z 的比较前先用 `$isunknown` 过滤
- [ ] 同一份属性既用于仿真也用于形式验证（保持唯一源码）

**覆盖面**

- [ ] 安全性（坏事不发生）、活性（好事最终发生）、不变式三类都有
- [ ] 握手、FIFO、互斥、死锁、复位后初值等通用场景都有断言
- [ ] 协议类断言覆盖了超时（有界活性 `##[1:N]`）而非只写理想时序

**可维护性**

- [ ] 断言通过 `bind` 与 RTL 解耦，不改动设计代码
- [ ] 关键比对类断言（局部变量）已用波形验证过一次
- [ ] 断言失败信息可读（带 `else $error(...)` 或清晰命名）
