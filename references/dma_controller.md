# DMA 控制器与数据一致性验证

> 适用范围：SoC 中的 DMA 控制器验证，含描述符/链表、内存一致性、对齐与越界、错误处理
> 约定：示例以 SystemVerilog + UVM 为主；DMA 的难点不在"搬数据"，而在描述符解析、cache 一致性、边界与错误恢复

## 目录

1. [DMA 验证概述](#1-dma-验证概述)
2. [描述符与链表](#2-描述符与链表)
3. [内存一致性与 cache 交互](#3-内存一致性与-cache-交互)
4. [对齐与地址越界](#4-对齐与地址越界)
5. [错误处理与中断](#5-错误处理与中断)
6. [验证场景与断言](#6-验证场景与断言)
7. [检查清单](#7-检查清单)

---

## 1. DMA 验证概述

DMA 控制器按传输类型分四类，验证重点各异：

| 传输类型 | 说明 | 关键验证点 |
|---------|------|-----------|
| 内存→内存 | 纯搬运 | 长度、地址、性能 |
| 内存→外设 | 送数据给外设 | 与外设握手、FIFO 水位 |
| 外设→内存 | 从外设收数据 | 突发大小、背压 |
| scatter-gather | 链表多段搬运 | 描述符解析、链表遍历、多段拼接 |

核心检查维度：**描述符解析正确性、地址对齐、区域越界、cache 一致性、错误恢复**。

---

## 2. 描述符与链表

描述符是 DMA 的"指令"，链表支持多段不连续搬运：

```systemverilog
// DMA 描述符结构（环形链表）
typedef struct packed {
    logic [31:0] src_addr;
    logic [31:0] dst_addr;
    logic [15:0] length;
    logic        irq_en;   // 完成后是否发中断
    logic        last;     // 链表结束标志
} dma_desc_t;

// 链表搬运序列
class dma_ll_seq extends uvm_sequence #(dma_item);
    `uvm_object_utils(dma_ll_seq)

    task body();
        dma_item item;
        `uvm_do_with(item, {
            src_addr  == 32'h1000;
            dst_addr  == 32'h2000;
            length    == 16'h100;   // 256 字节
            chain     == 1;         // 链表模式
        })
    endtask
endclass
```

验证要点：

- **描述符字段**：源/目的/长度/中断使能/链表指针各字段解析
- **链表遍历**：多描述符连续搬运、`last` 标志正确终止
- **环形缓冲**：描述符回绕、空/满状态
- **异常描述符**：长度 0、非法地址、链表指针自环

---

## 3. 内存一致性与 cache 交互

DMA 直接读写内存，与 CPU 的 cache 之间必须保证数据一致，否则 CPU 读到旧数据：

| 场景 | 问题 | 处理 |
|------|------|------|
| CPU 写 → DMA 读 | 数据还在 cache，未刷到内存 | DMA 前 cache flush |
| DMA 写 → CPU 读 | CPU cache 里是旧值 | DMA 后 cache invalidate |
| 非缓存区 | 无 cache，无一致性问题 | 用 non-cacheable 区 |

```systemverilog
// DMA 传输前后的 cache 维护序列
class dma_cache_seq extends uvm_sequence #(dma_item);
    `uvm_object_utils(dma_cache_seq)

    task body();
        dma_item item;
        // 1) CPU 侧 flush：把脏数据写回内存
        flush_cache(src_addr, length);
        // 2) 发起 DMA
        `uvm_do_with(item, { src_addr == src; dst_addr == dst; })
        // 3) CPU 侧 invalidate：使 cache 行失效
        invalidate_cache(dst_addr, length);
    endtask

    task flush_cache(bit [31:0] addr, bit [15:0] len);
        // cache 维护操作
    endtask

    task invalidate_cache(bit [31:0] addr, bit [15:0] len);
        // cache 维护操作
    endtask
endclass
```

> 一致性验证的核心：构造"CPU 写 → DMA 读 → CPU 读回"和"DMA 写 → CPU 读"两条数据通路，比对最终值。缓存行大小、对齐对 flush/invalidate 范围的影响要覆盖。

---

## 4. 对齐与地址越界

DMA 对地址对齐和区域边界有硬约束：

```systemverilog
module dma_checker(input logic clk, rst_n, dma_valid,
                   input logic [31:0] src_addr, dst_addr,
                   input logic [15:0] length,
                   input logic [31:0] region_base, region_size);
    // 地址按 4 字节（burst 大小）对齐
    property p_addr_aligned;
      @(posedge clk) disable iff (!rst_n)
      dma_valid |-> (src_addr[1:0] == 2'b00) && (dst_addr[1:0] == 2'b00);
    endproperty
    assert property (p_addr_aligned);

    // 传输不越出目标区域
    property p_in_region;
      @(posedge clk) disable iff (!rst_n)
      dma_valid |-> ((dst_addr + length) <= (region_base + region_size));
    endproperty
    assert property (p_in_region);
endmodule
```

验证要点：

- **对齐**：非对齐地址被拒绝或自动对齐（按规格）
- **越界**：地址 + 长度越过区域边界时的行为
- **地址回绕**：地址溢出 32 位（wrap）不应静默回绕
- **长度边界**：长度 0、最大长度、跨页/跨块

---

## 5. 错误处理与中断

DMA 错误类型与恢复：

| 错误 | 触发 | 期望行为 |
|------|------|---------|
| 总线错误 | 访问非法地址 | 上报、停止、可查询状态 |
| 超时 | 外设无响应 | 超时中断、放弃传输 |
| 描述符错误 | 非法描述符 | 报错并停止链表 |
| FIFO 溢出 | 外设速度不匹配 | 溢出标志、重传或丢弃 |

```systemverilog
// DMA 完成中断断言：传输结束且 irq_en 时，中断必须置位
module dma_irq_checker(input logic clk, rst_n, done, irq_en, irq);
    property p_done_irq;
      @(posedge clk) disable iff (!rst_n)
      (done && irq_en) |-> irq;
    endproperty
    assert property (p_done_irq);
endmodule
```

> 错误恢复是 DMA 验证的深水区：错误发生后，状态机能否回到 idle、链表是否可重传、错误计数与中断是否正确。用定向注入覆盖每种错误，再做错误后恢复。

---

## 6. 验证场景与断言

| 场景 | 注入 | 期望 |
|------|------|------|
| 正常搬运 | 随机地址/长度 | 数据一致 |
| 链表多段 | 3~10 段描述符 | 各段按序搬运 |
| 错误恢复 | 中途注入总线错误 | 停止、状态可查、可重传 |
| cache 一致 | CPU/DMA 交替访问 | 最终值一致 |
| 性能 | 大块连续搬运 | 吞吐达到规格 |

```systemverilog
// 传输完成数据一致性：DMA 搬完后，目的内存等于源内存
module dma_data_checker(input logic clk, rst_n, dma_done,
                        input logic [31:0] src_data, dst_data);
    property p_data_match;
      @(posedge clk) disable iff (!rst_n)
      dma_done |-> (dst_data == src_data);
    endproperty
    assert property (p_data_match);
endmodule
```

---

## 7. 检查清单

**描述符与链表**

- [ ] 描述符各字段解析正确
- [ ] 链表多段搬运、`last` 终止、环形回绕覆盖
- [ ] 非法描述符（长度 0 / 非法地址 / 自环）覆盖

**一致性与边界**

- [ ] CPU 写→DMA 读、DMA 写→CPU 读两条通路数据一致
- [ ] cache flush / invalidate 时序与范围覆盖
- [ ] 对齐、越界、地址回绕、长度边界覆盖

**错误与中断**

- [ ] 总线错误 / 超时 / FIFO 溢出有注入用例
- [ ] 错误后状态机可恢复、可重传
- [ ] 完成中断、错误中断上报正确

**断言**

- [ ] 地址对齐、区域越界、完成数据一致均有断言
- [ ] 每条断言带时钟与 `disable iff (!rst_n)`
