# 存储与内存控制器验证（eMMC / SD / NAND / SRAM / ECC / FIFO）

> 适用范围：片上 SRAM/Flash 控制器、eMMC/SD 存储控制器、ECC 编解码、通用 FIFO 的模块级验证
> 约定：示例以 SystemVerilog + UVM 为主；存储类验证的核心是"读写正确性 + 边界 + 错误注入"

## 目录

1. [存储验证概述](#1-存储验证概述)
2. [SRAM 控制器验证](#2-sram-控制器验证)
3. [Flash 控制器验证](#3-flash-控制器验证)
4. [eMMC 与 SD 验证](#4-emmc-与-sd-验证)
5. [ECC 验证](#5-ecc-验证)
6. [FIFO 专题](#6-fifo-专题)
7. [常见错误写法](#7-常见错误写法)
8. [检查清单](#8-检查清单)

---

## 1. 存储验证概述

存储类控制器验证的共同主线：**地址译码 → 读写时序 → 数据完整性 → 边界 → 错误注入**。

| 存储类型 | 读写粒度 | 关键验证点 |
|---------|---------|-----------|
| SRAM | 字节/字 | byte enable、读写冲突、双端口竞争 |
| NOR Flash | 字随机读、块擦除 | 擦除对齐、写前擦除、读改写 |
| NAND Flash | 页编程、块擦除 | 坏块管理、ECC、页内部分编程 |
| eMMC/SD | 块(512B) | 命令/响应、CSD/CID、块读块写、CRC |
| 通用 FIFO | 字 | 满空标志、深度、阈值、亚稳态 |

> 存储验证的"数据完整性"不能只靠读回等于写入：还要覆盖地址重叠、连续读写、跨页/跨块、复位后内容保持等场景。

---

## 2. SRAM 控制器验证

SRAM 控制器关注 **byte enable、读改写（RMW）、双端口竞争**：

```systemverilog
// SRAM 控制器写序列：覆盖 byte enable 组合
class sram_write_seq extends uvm_sequence #(sram_item);
    `uvm_object_utils(sram_write_seq)

    task body();
        sram_item item;
        // 全字节写
        `uvm_do_with(item, { addr == 10'h100; be == 4'b1111; })
        // 单字节写
        `uvm_do_with(item, { addr == 10'h101; be == 4'b0001; })
        // 读改写：部分字节使能
        `uvm_do_with(item, { addr == 10'h102; be == 4'b0110; })
    endtask
endclass
```

验证要点：

- **byte enable 全组合**：4 位 be 的 16 种组合（含 0）
- **读-写同地址同拍**：行为由规格定义（写优先 / 读旧值 / 未定义）
- **双端口竞争**：两口同时写同一地址、一口读一口写
- **复位后内容**：复位后 SRAM 内容是否清空（多数不清空，需按规格）

---

## 3. Flash 控制器验证

NOR 与 NAND 差异大，分别建模：

| 特性 | NOR | NAND |
|------|-----|------|
| 读 | 随机按字读 | 按页读 |
| 写 | 字编程（写前擦除） | 页编程 |
| 擦除 | 块擦除 | 块擦除 |
| 坏块 | 少 | 需坏块管理 |

```systemverilog
// NAND 页编程：编程期间忙信号、页内偏移
class nand_prog_seq extends uvm_sequence #(nand_item);
    `uvm_object_utils(nand_prog_seq)

    task body();
        nand_item item;
        `uvm_do_with(item, {
            op        == PAGE_PROGRAM;
            col       == 0;
            row       == 0;            // 页地址
            data_len  == 2048;         // 一页
        })
        // 等待 busy 释放
        wait_ready();
    endtask

    task wait_ready();
        // 轮询 busy 位直到就绪
    endtask
endclass
```

验证要点：

- **擦除对齐**：地址不按块对齐时被拒绝或自动对齐
- **写前擦除**：对已编程单元再写是否报错
- **坏块管理**：坏块标记、跳过坏块、ECC 纠错
- **页内部分编程**：同一页多次部分编程的次数限制

---

## 4. eMMC 与 SD 验证

eMMC/SD 通过 **命令/响应 + 数据块** 传输。核心验证点是命令序列与 CRC：

```systemverilog
// eMMC/SD 块读命令序列
class emmc_read_seq extends uvm_sequence #(emmc_item);
    `uvm_object_utils(emmc_read_seq)

    task body();
        emmc_item item;
        // CMD18: 多块读
        `uvm_do_with(item, { cmd == CMD18; arg == 32'h0000_1000; })
        // 接收 512B 数据块 + CRC16
        // ... 数据接收与 CRC 校验 ...
    endtask
endclass
```

验证要点：

- **命令/响应**：R1/R2/R3 响应类型、响应超时
- **CSD/CID**：容量、速率等级等配置字段读回正确
- **块读写**：单块/多块、跨块边界、CRC 校验
- **数据线 CRC**：注入 CRC 错误验证重传/报错
- **命令 CRC**：命令 CRC 错时不应响应

---

## 5. ECC 验证

ECC 最常见的 SEC-DED（单比特纠错、双比特检错）用汉明码实现。验证重点是**纠错与检错边界**：

```systemverilog
// ECC 校验器：纠错后数据、错误标志
class ecc_checker extends uvm_component;
    function bit [6:0] syndrome(bit [63:0] data, bit [7:0] parity);
        // 计算校验子：data 与 parity 重新异或
        bit [6:0] s = '0;
        for (int i = 0; i < 64; i++)
            if (data[i]) s = s ^ i[6:0];
        for (int i = 0; i < 7; i++)
            if (parity[i]) s = s ^ (1 << i);
        return s;
    endfunction
endclass
```

验证要点：

- **单比特纠错**：64 个 bit 位置各翻转一次，验证纠错正确
- **双比特检错**：任意两 bit 翻转，验证能检出（不纠错）
- **全零/全一**：数据全 0、全 1 的校验正确
- **scrubbing**：定期扫描修正软错误（若支持）
- **校验位本身错误**：parity 位翻转也能检测

---

## 6. FIFO 专题

FIFO 是验证高频对象，满空标志与跨时钟域指针是核心：

```systemverilog
// 异步 FIFO 检查器：满空不冲突、不溢出不下溢
module fifo_checker(input logic wclk, rclk, wrst_n, rrst_n,
                    input logic push, pop, full, empty);
    property p_no_full_empty;
      @(posedge wclk) disable iff (!wrst_n)
      !(full && empty);
    endproperty
    assert property (p_no_full_empty);

    property p_no_overflow;
      @(posedge wclk) disable iff (!wrst_n)
      push |-> !full;
    endproperty
    assert property (p_no_overflow);

    property p_no_underflow;
      @(posedge rclk) disable iff (!rrst_n)
      pop |-> !empty;
    endproperty
    assert property (p_no_underflow);
endmodule
```

验证要点：

- **满空标志**：写满时 full、读空时 empty，且不同时为 1
- **深度边界**：深度 1 / 2 / 2^n 的边界行为
- **指针同步**：写指针格雷码同步到读时钟域，读指针反向
- **几乎满/几乎空**：阈值中断/背压信号
- **跨时钟域**：快写慢读、慢写快读两种速率组合

> 异步 FIFO 的指针同步是经典亚稳态风险点，配合 CDC 检查（见 `references/cdc_verification.md`）一起做。

---

## 7. 常见错误写法

| 错误 | 后果 | 正确做法 |
|------|------|---------|
| 只验证读回等于写 | 漏掉地址重叠/边界 | 加随机地址 + 重叠 + 边界序列 |
| 忽略 byte enable | 部分写被当成全写 | be 全组合覆盖 |
| FIFO 满空标志同拍判断 | 边界竞态漏检 | 用断言约束 `!(full && empty)` |
| ECC 只测单比特 | 双比特误纠错漏检 | 单纠双检边界都测 |
| 跨页/跨块读写不测 | 地址环绕 bug | 覆盖跨页、跨块、wrap |

---

## 8. 检查清单

**通用**

- [ ] 随机地址 + 边界地址 + 重叠地址读写覆盖
- [ ] 复位后内容行为按规格验证
- [ ] 数据完整性用随机数据 + 特定模式（全 0/全 1/棋盘格）

**SRAM / Flash**

- [ ] SRAM byte enable 全组合覆盖
- [ ] SRAM 双端口竞争覆盖
- [ ] Flash 擦除对齐、写前擦除、坏块管理覆盖

**eMMC / SD / ECC**

- [ ] 命令/响应类型与超时覆盖
- [ ] 块读写 + CRC 错误注入覆盖
- [ ] ECC 单比特全位置纠错、双比特检错覆盖

**FIFO**

- [ ] 满空标志不冲突、不溢出不下溢有断言
- [ ] 深度边界、几乎满/几乎空覆盖
- [ ] 跨时钟域速率组合（快写慢读 / 慢写快读）覆盖
