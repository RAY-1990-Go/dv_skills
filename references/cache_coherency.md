# 缓存一致性协议验证（CHI / ACE / CCIX）

> 适用范围：多核/多加速器 SoC 的缓存一致性验证，含 CHI / ACE / CCIX 协议、snoop、状态转换与数据一致性
> 约定：一致性验证以"协议状态机 + 数据正确性 + 性能"为主线；示例以 SystemVerilog + SVA 为主

## 目录

1. [一致性基础](#1-一致性基础)
2. [CHI 协议概览](#2-chi-协议概览)
3. [ACE 协议概览](#3-ace-协议概览)
4. [CCIX 概览](#4-ccix-概览)
5. [一致性验证要点](#5-一致性验证要点)
6. [一致性验证场景](#6-一致性验证场景)
7. [断言与覆盖率](#7-断言与覆盖率)
8. [检查清单](#8-检查清单)

---

## 1. 一致性基础

缓存一致性解决"多个缓存持有同一地址数据时，如何保证读到的都是最新值"。基础状态机：

| 状态 | 全称 | 含义 |
|------|------|------|
| M | Modified | 本行已改，是唯一有效副本，需写回内存 |
| E | Exclusive | 本行与内存一致，且是唯一缓存副本 |
| S | Shared | 多个缓存都持有，与内存一致 |
| I | Invalid | 本行无效 |
| O | Owned | 本行是"所有者"，负责写回，其它缓存可共享（MOESI 扩展） |

```systemverilog
// MESI 状态机模型（简化）
typedef enum logic [1:0] {I, S, E, M} mesi_state_e;

class mesi_model extends uvm_component;
    mesi_state_e state;

    function mesi_state_e next_state(mesi_state_e cur, logic cpu_rd, cpu_wr, snoop_inv);
        // 简化转换：实际按协议完整实现
        case (cur)
            I: if (cpu_rd) return E;
            S: if (cpu_wr) return M;
            M: if (snoop_inv) return I;
            default: return cur;
        endcase
    endfunction
endclass
```

> 状态机的"非法转换"是 bug 高发区：例如 M 状态直接变 S 而没写回、E 状态收到 snoop 后仍保持 E。验证要用协议检查器逐个转换打表。

---

## 2. CHI 协议概览

CHI（Coherent Hub Interface，AMBA 5）用**通道**承载事务，取代 ACE 的地址/数据总线：

| 通道 | 方向 | 承载内容 |
|------|------|---------|
| REQ | 请求方 → 互联 | 读/写/原子请求 |
| RSP | 互联 → 请求方 | 响应、完成 |
| DAT | 双向 | 数据 |
| SNP | 互联 → 缓存 | snoop 请求 |

常见事务类型：ReadShared、ReadUnique、ReadOnce、WriteUnique、WriteBack、CleanUnique、原子操作（Atomic）。

> CHI 的难点在**事务生命周期**：一个请求要经历 REQ → 可能 snoop 其它缓存 → 取数据 → RSP/DAT 完成，中间还有重试（Retry）、去重（Deallocation）等控制。验证时用协议检查器盯住"每个 REQ 都有且仅有一个完成响应"。

---

## 3. ACE 协议概览

ACE 在 AXI4 基础上增加 snoop 通道，让缓存控制器参与一致性：

| 通道 | 说明 |
|------|------|
| AC（snoop 地址） | 互联向主端发起 snoop |
| CR（snoop 响应） | 主端对 snoop 的应答 |
| CD（snoop 数据） | snoop 命中的脏数据写回 |

ACE 支持 barrier 事务（Memory Barrier / Sync Barrier），用于保证多核间的顺序。

```systemverilog
// ACE snoop 响应检查：收到 snoop 后必须在规定拍内应答
module ace_snoop_checker(input logic clk, rst_n,
                         input logic acvalid, acready,
                         input logic crvalid, crready);
    property p_snoop_resp;
      @(posedge clk) disable iff (!rst_n)
      (acvalid && acready) |-> ##[1:8] (crvalid && crready);
    endproperty
    assert property (p_snoop_resp);
endmodule
```

---

## 4. CCIX 概览

CCIX（Cache Coherent Interconnect for Accelerators）在 PCIe 物理层之上做缓存一致性，用于 CPU 与加速器（FPGA/ASIC）之间的数据共享。核心是 **Agent** 概念：

- Requester Agent：发起一致性请求
- Home Agent：负责地址空间的排序与一致性点

> CCIX 验证与 CHI/ACE 思路一致，但多了 PCIe 链路层（TLP 封装、流控、重传）的干扰，错误注入要覆盖链路层重传与乱序。

---

## 5. 一致性验证要点

| 要点 | 说明 |
|------|------|
| 状态转换合法性 | 每个状态的所有转换打表，非法转换即报错 |
| snoop 正确性 | 收到 snoop 后正确响应、脏数据写回 |
| 写回正确性 | 脏行驱逐前必须写回内存 |
| barrier 语义 | 多核间的顺序与可见性 |
| 数据正确性 | 多核并发读写同一地址，最终一致 |

```systemverilog
// 一致性检查器：状态转换 + snoop + 写回
module coherency_checker(input logic clk, rst_n,
                         input logic [1:0] line_state,
                         input logic snoop_inv, snoop_ack, evict, writeback);
    localparam logic [1:0] INVALID = 2'b00;
    localparam logic [1:0] DIRTY   = 2'b11;

    // 收到 snoop invalidate 后，缓存行必须失效并应答
    property p_snoop_invalidate;
      @(posedge clk) disable iff (!rst_n)
      snoop_inv |-> ##[1:2] snoop_ack && (line_state == INVALID);
    endproperty
    assert property (p_snoop_invalidate);

    // 脏行被驱逐前必须先写回内存
    property p_writeback_before_evict;
      @(posedge clk) disable iff (!rst_n)
      (line_state == DIRTY) && evict |-> writeback;
    endproperty
    assert property (p_writeback_before_evict);
endmodule
```

---

## 6. 一致性验证场景

| 场景 | 描述 | 期望 |
|------|------|------|
| 多核读同一行 | 两个核都读同一地址 | 都命中 S，数据一致 |
| 一核写其它读 | 核 A 写后核 B 读 | B 读到 A 的新值（写回/转发） |
| 行迁移 | 数据在核间传递 | 正确升级/降级状态 |
| 脏行驱逐 | M 行被驱逐 | 写回内存后再失效 |
| 并发写 | 两核同时写同一行 | 串行化，最终一致 |
| barrier | 多核间顺序 | 前后访问有序 |

> 一致性的"最终一致"要靠 scoreboard 或 reference model 判定：用多核并发随机序列 + 按地址记录写序列，比对每个核读到的值是否来自"合法的最近写"。

---

## 7. 断言与覆盖率

覆盖率模型：缓存行状态转换、snoop 类型、事务类型、数据共享模式。

```systemverilog
// 一致性覆盖率：状态转换 + snoop 类型
class coherency_cov extends uvm_subscriber #(coh_trans);
    covergroup cg;
        cp_state_trans: coverpoint trans.from_state {
            bins i_to_s = {I};
            bins e_to_m = {E};
            bins m_to_i = {M};
        }
        cp_snoop_type: coverpoint trans.snoop_type {
            bins inv  = {SNOOP_INV};
            bins read = {SNOOP_READ};
            bins clean = {SNOOP_CLEAN};
        }
        cross cp_state_trans, cp_snoop_type;
    endgroup
endclass
```

> 一致性 bug 大多是"状态机角落 + 多核并发"的组合，单纯随机很难命中。用协议检查器 + 状态转换覆盖率引导，比无方向随机更有效。

---

## 8. 检查清单

**协议**

- [ ] 状态转换全打表，非法转换即报错
- [ ] 每个请求有且仅有一个完成响应（无丢失/重复）
- [ ] snoop 收到即应答，脏数据正确写回

**数据与顺序**

- [ ] 多核并发读写的最终一致性（scoreboard 判定）
- [ ] 脏行驱逐前写回、读转发正确
- [ ] barrier 事务保证顺序与可见性

**覆盖率**

- [ ] 状态转换、snoop 类型、事务类型全覆盖
- [ ] 多核共享/独占/迁移/驱逐场景都有用例

**断言**

- [ ] snoop 应答、写回、完成配对均有断言
- [ ] 每条断言带时钟与 `disable iff (!rst_n)`
