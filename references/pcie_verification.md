# PCIe 验证指南

> 适用范围：PCIe Endpoint / Root Complex / Switch 端口的 RTL 与子系统级验证（TLP 层及以上）
> 约定：协议语义参考 PCI Express Base Specification 3.0 ~ 6.0，示例基于 UVM 1.2 / IEEE 1800.2

## 目录

1. [基础与验证范围](#1-基础与验证范围)
2. [拓扑与配置空间](#2-拓扑与配置空间)
3. [TLP 与事务规则](#3-tlp-与事务规则)
4. [链路训练与 LTSSM](#4-链路训练与-ltssm)
5. [流控（Credit）](#5-流控credit)
6. [错误处理与 AER](#6-错误处理与-aer)
7. [中断与电源管理](#7-中断与电源管理)
8. [参考模型与比对](#8-参考模型与比对)
9. [断言与覆盖率](#9-断言与覆盖率)
10. [测试场景清单](#10-测试场景清单)
11. [常见错误写法](#11-常见错误写法)
12. [检查清单](#12-检查清单)

---

## 1. 基础与验证范围

### 1.1 分层

| 层 | 内容 | 本指南覆盖 |
|----|------|-----------|
| Transaction（TLP） | 读写、配置、消息、Completion | 重点 |
| Data Link（DLLP） | Ack/Nak、重传、LCRC、流控信用 | 部分（重传与信用） |
| Physical | 编码、串并转换、均衡、LTSSM | 仅 LTSSM 状态机 |

### 1.2 速率与编码

| 代际 | 速率 | 编码 | 单 lane 有效带宽（近似） |
|------|------|------|------------------------|
| Gen1 | 2.5 GT/s | 8b/10b | 250 MB/s |
| Gen2 | 5.0 GT/s | 8b/10b | 500 MB/s |
| Gen3 | 8.0 GT/s | 128b/130b | 985 MB/s |
| Gen4 | 16 GT/s | 128b/130b | 1.97 GB/s |
| Gen5 | 32 GT/s | 128b/130b | 3.94 GB/s |
| Gen6 | 64 GT/s | PAM4 + FLIT 模式 | 7.56 GB/s |

> 有效带宽按编码开销与 TLP 头部/链路开销估算，不是精确值；性能验证必须用实际 TLP 流量测。

### 1.3 不覆盖的内容

- PHY 电气特性、均衡系数收敛、误码率测试（属 PHY 验证与硅后测试）
- CXL / CCIX 等上层协议一致性
- 系统 BIOS 枚举流程的正确性（只验证 DUT 对枚举的响应）

---

## 2. 拓扑与配置空间

### 2.1 基本拓扑

```text
CPU ── RC(Root Complex) ── Switch ── EP(Endpoint)
                              └───── EP
```

- **RC**：产生配置请求、发起枚举、管理总线号分配
- **EP**：响应配置、BAR 命中、发起 DMA
- **Switch**：按 BDF 路由 TLP，并对 Type1 配置请求做转发与总线号改写

### 2.2 BDF 与 ECAM

- 地址三段：`Bus[7:0]` / `Device[4:0]` / `Function[2:0]`，共 16 bit
- ECAM 访问地址：`ECAM_BASE + (bus << 20) + (dev << 15) + (func << 12) + offset`
- 每个 Function 配置空间 4 KB（低 256B 是 PCI 兼容区）

### 2.3 配置空间关键区

| 区间 | 内容 | 验证关注点 |
|------|------|-----------|
| 0x00 | Vendor/Device ID、Command/Status | 只读值、Command 位开关生效 |
| 0x10 ~ 0x24 | BAR0 ~ BAR5 | 大小协商、64-bit BAR 成对、预取属性 |
| 0x34 | Capability Pointer | 链表不越界、不循环 |
| 0x3C | Interrupt Line/Pin | INTx 映射 |
| 0x100+ | PCIe Capability、MSI/MSI-X、AER、PM | 版本、能力位与实现一致 |

### 2.4 BAR 大小协商

正确流程（每个 BAR 单独做，`/W` 表示按 BAR 宽度写）：

1. 读回原值备份
2. 写入全 1
3. 读回掩码，能写 1 的位表示可解码
4. 计算大小 = `~(mask & ~0x3) + 1`（低 2 位是类型/预取标志，必须忽略）
5. 恢复原值

```systemverilog
// BAR sizing：64-bit BAR 要成对处理
function automatic bit [63:0] bar_size(bit [63:0] mask, bit is_64bit);
    bit [63:0] m = mask & ~64'hF;      // 低 4 位是属性位，不参与大小计算
    if (!is_64bit) m[63:32] = '0;      // 32-bit BAR 只在高位全 1
    return (~m) + 64'd1;
endfunction
```

常见陷阱：把 BAR 的属性位算进大小；64-bit BAR 只处理低 32 位；BAR 全 1 写回后未恢复原值就发起后门访问。

---

## 3. TLP 与事务规则

### 3.1 头部关键字段

| 字段 | 位宽 | 说明 |
|------|------|------|
| Fmt | 2 | 头部宽度 + 是否带数据 |
| Type | 5 | 事务类型 |
| Length | 10 | 数据长度（DW），0 表示 1024 DW |
| TC | 3 | Traffic Class |
| Attr | 3 | 含 Relaxed Ordering / ID-based Ordering |
| TD | 1 | TLP Digest（含 ECRC） |
| EP | 1 | Poisoned 数据 |
| Requester ID / Tag | 16 / 5(或 8) | 请求标识，Completion 必须原样带回 |
| First/Last DW BE | 4+4 | 字节使能 |

### 3.2 常用 Fmt + Type 组合

| 事务 | Fmt | Type | 说明 |
|------|-----|------|------|
| MRd | 00 / 01 | 00000 | 00=32-bit 地址，01=64-bit |
| MWr | 10 / 11 | 00000 | 带数据；10=32-bit，11=64-bit |
| CfgRd0 / CfgWr0 | 00 / 10 | 00100 | 直接连到 EP |
| CfgRd1 / CfgWr1 | 00 / 10 | 00101 | 经 Switch 转发，需改总线号 |
| Cpl / CplD | 00 / 10 | 01010 | CplD 带读数据 |
| Msg / MsgD | 01 / 11 | 1_0rrr / 1_1rrr | 消息事务 |

### 3.3 事务规则（验证必查）

- **Non-Posted 必须有 Completion**：MRd、CfgRd、IORd 都要返回 Cpl/CplD，除非链路训练失败
- **Posted 不返回 Completion**：MWr、Msg 不能有 Cpl，出现即错
- **Tag 唯一**：同一 Requester 在 Completion 返回前不得复用同一 Tag
- **Completion 可乱序**：不同 Tag 的 Cpl 允许乱序返回，不能假设顺序
- **CplD 长度**：Byte Count 与实际数据长度、请求 Length 必须匹配（允许 split 成多个 CplD）
- **Status**：`SC`（成功）/ `UR`（不支持请求）/ `CA`（配置错）/ `CRS`（需重试）必须被驱动解析
- **Poison**：EP=1 的 TLP 数据不可信，DUT 不能写入存储
- **4 KB 边界**：单个 TLP 不得跨 4 KB 地址边界（Gen1/2 强制，后续版本 Relaxed）

---

## 4. 链路训练与 LTSSM

### 4.1 主要状态

| 状态 | 作用 | 验证关注点 |
|------|------|-----------|
| Detect | 检测对端存在 | 上电/复位后能进入 |
| Polling | 位锁定、极性反转 | 极性反转（PN 互换）后仍能训练 |
| Configuration | 协商链路号/宽度 | lane 反转、宽度降级 |
| L0 | 正常传输 | TLP 进出 |
| Recovery | 速率/宽度重协商 | 从 Gen1 升到目标速率、降级恢复 |
| L0s / L1 / L2 | 低功耗 | 进出条件、退出延迟 |
| Disabled / Hot Reset / Loopback | 特殊 | 热复位后重新训练 |

### 4.2 速率与宽度协商

- 上电先以 Gen1 训练到 L0，再通过 Recovery 逐级升速
- 宽度协商取双方支持的交集，支持 x1/x2/x4/x8/x16
- **降级不是错误**：对端仅 x4 时协商成 x4 属正常，但需检查 DUT 是否按实际宽度工作

### 4.3 常见训练异常

- lane 反转（Lane 0 接对端 Lane N）未处理
- 极性反转（差分 P/N 交换）未处理
- 升速失败后未回退到低速率，导致链路不稳
- Recovery 期间误发 TLP

---

## 5. 流控（Credit）

### 5.1 信用类型

| 类别 | 头信用 | 数据信用 | 用途 |
|------|--------|---------|------|
| Posted (P) | PH | PD | MWr、Msg |
| Non-Posted (NP) | NPH | NPD | MRd、CfgRd、IORd |
| Completion (CPL) | CPH | CPD | Cpl、CplD |

- 头信用单位：1 个 TLP 头；数据信用单位：16 字节
- 初始化阶段通过 InitFC1/InitFC2 DLLP 交换，双方都完成后才允许发 TLP

### 5.2 验证要点

- 信用为 0 时必须停止发送对应类型 TLP（不能"先发后补"）
- 收到 UpdateFC 后恢复发送，且不得超发
- 三类信用独立计数，NP 信用耗尽不应阻塞 Posted
- 信用计数溢出/下溢即协议错

---

## 6. 错误处理与 AER

### 6.1 错误分类

| 类别 | 典型来源 | 上报方式 |
|------|---------|---------|
| Correctable | Bad TLP、Bad DLLP、Replay Timer 超时、Receiver Error | AER Correctable Error Status |
| Non-Fatal | Poisoned TLP、Cpl 超时、UR/CA 作为 completer | AER Uncorrectable Error Status |
| Fatal | 链路训练失败、Malformed TLP、Flow Control 协议错 | AER Uncorrectable Error Status + Fatal |

### 6.2 验证要点

- 注入 Bad TLP / Bad LCRC 后，DLLP 层必须 Nak 并重传，重传成功不算错误
- 重传次数超过阈值才上报 Correctable Error
- AER 状态位、掩码位、严重度寄存器三者行为要分开测：**置位 ≠ 上报中断**
- Poisoned TLP 写入存储必须被丢弃，且置 `Uncorrectable Error Status`
- Cpl 超时（Completion Timeout）按设备配置的 Range 触发，不能写死固定延迟
- ECRC 校验：发送侧 TD=1 时计算、接收侧校验失败要能上报

---

## 7. 中断与电源管理

### 7.1 中断

| 方式 | 关键点 |
|------|--------|
| INTx | 电平/消息信号中断，需测共享与释放 |
| MSI | 单地址 + data，数量为 2 的幂，最多 32 |
| MSI-X | Table + PBA，最多 2048 个向量，支持 per-vector mask |

MSI-X 验证要点：

- Table 位于 BAR 指示的地址，BIR 与 offset 必须解析正确
- Pending 位在 mask 期间置位，解除 mask 后必须补发一次
- 向量号与队列映射要一一对应，不能串扰

### 7.2 电源管理

| 状态 | 进入条件 | 退出要求 |
|------|---------|---------|
| D0 | 正常工作 | — |
| D1/D2 | 可选 | 需恢复配置 |
| D3hot | PMCSR 写 3 | 通过配置写回 D0，需重新初始化内部状态 |
| D3cold | 掉电 | 需 Fundamental Reset 后重新枚举 |

验证要点：D3hot → D0 后配置空间保留、内部状态复位；ASPM L1 进出不影响已发出的 Non-Posted 事务完成；PME 上报路径与 `PME_Status/Enable` 配合正确。

---

## 8. 参考模型与比对

### 8.1 事务级建模

```systemverilog
class pcie_tlp extends uvm_sequence_item;
    rand tlp_fmt_e   fmt;
    rand tlp_type_e  type;
    rand bit [9:0]   len;          // DW
    rand bit [63:0]  addr;
    rand bit [7:0]   tag;
    rand bit [15:0]  requester_id;
    rand bit [31:0]  data[];

    constraint c_len {
        len inside {[1:1024]};
        data.size() == len;
    }
    constraint c_addr_align {
        (addr % 4) == 0;                        // DW 对齐
        (addr[11:0] + len * 4) <= 4096;         // 不跨 4KB 边界
    }
    `uvm_object_utils(pcie_tlp)
endclass
```

### 8.2 Completion 匹配（按 Tag）

```systemverilog
class pcie_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(pcie_scoreboard)

    // 每个 Requester 的未完成请求：tag -> 请求
    pcie_tlp exp_q[bit[15:0]][bit[7:0]][$];
    bit [63:0] ref_mem[bit[63:0]];
    int m_mismatch;

    uvm_analysis_imp_req #(pcie_tlp, pcie_scoreboard) req_imp;
    uvm_analysis_imp_cpl #(pcie_tlp, pcie_scoreboard) cpl_imp;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        req_imp = new("req_imp", this);
        cpl_imp = new("cpl_imp", this);
    endfunction

    // 请求侧：登记 tag，并维护理想存储
    virtual function void write_req(pcie_tlp t);
        if (t.type == TLP_MWR) begin
            foreach (t.data[i]) ref_mem[t.addr + i*4] = t.data[i];
            return;                                  // Posted 不产生 Completion
        end
        exp_q[t.requester_id][t.tag].push_back(t);
    endfunction

    // 完成侧：按 tag 取回请求并比对
    virtual function void write_cpl(pcie_tlp t);
        pcie_tlp e;
        if (!exp_q.exists(t.requester_id) || exp_q[t.requester_id][t.tag].size() == 0) begin
            `uvm_error("PCIE_ORPHAN_CPL", $sformatf("无对应请求的 Completion tag=%0d", t.tag))
            return;
        end
        e = exp_q[t.requester_id][t.tag].pop_front();

        if (t.status != CPL_SC) begin
            `uvm_info("PCIE_CPL_STATUS", $sformatf("tag=%0d status=%0d", t.tag, t.status), UVM_MEDIUM)
            return;
        end
        if (t.type == TLP_CPLD) begin
            for (int i = 0; i < t.len; i++) begin
                if (!ref_mem.exists(t.addr + i*4) || t.data[i] !== ref_mem[t.addr + i*4]) begin
                    m_mismatch++;
                    `uvm_error("PCIE_DATA_MISMATCH",
                        $sformatf("addr=0x%0h exp=0x%0h act=0x%0h",
                                  t.addr + i*4, ref_mem[t.addr + i*4], t.data[i]))
                    break;
                end
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        foreach (exp_q[rid, tag]) begin
            if (exp_q[rid][tag].size() != 0)
                `uvm_error("PCIE_CPL_MISSING", $sformatf("请求未返回 Completion rid=0x%0h tag=%0d", rid, tag))
        end
    endfunction
endclass
```

要点：

- 按 `Requester ID + Tag` 两级索引，避免不同设备的同号 Tag 串扰
- Posted（MWr）不登记 tag，也不期待 Completion
- 未初始化地址读回按 RIS、Completer 规则处理（一般返回全 0 或 UR），不要一律给 0
- `check_phase` 必须检查悬挂请求

---

## 9. 断言与覆盖率

### 9.1 关键断言

```systemverilog
// 1) Non-Posted 请求必须在超时窗口内收到 Completion
property p_np_req_needs_cpl;
    @(posedge clk) disable iff (!rst_n)
    (np_req_valid) |-> ##[1:CPL_TIMEOUT] cpl_valid;
endproperty

assert property (p_np_req_needs_cpl)
else `uvm_error("PCIE_SVA", "Non-Posted 请求超时未收到 Completion")

// 2) Posted 请求不得产生 Completion
property p_posted_no_cpl;
    @(posedge clk) disable iff (!rst_n)
    (posted_wr_valid) |-> ##[0:$] !cpl_valid_for_posted;
endproperty

assert property (p_posted_no_cpl)
else `uvm_error("PCIE_SVA", "Posted 请求不应产生 Completion")

// 3) 4 KB 边界：请求地址 + 长度不得跨越 4KB
property p_no_4k_cross;
    @(posedge clk) disable iff (!rst_n)
    (req_valid) |-> ((req_addr[11:0] + req_len * 4) <= 4096);
endproperty

assert property (p_no_4k_cross)
else `uvm_error("PCIE_SVA", "TLP 跨越 4KB 边界")
```

Tag 复用检查更适合用检查器（需要跨事务状态）：

```systemverilog
module pcie_tag_checker(
    input logic        clk,
    input logic        rst_n,
    input logic        req_valid,
    input logic [15:0] req_rid,
    input logic [7:0]  req_tag,
    input logic        cpl_valid,
    input logic [15:0] cpl_rid,
    input logic [7:0]  cpl_tag
);
    bit outstanding[bit[15:0]][bit[7:0]];

    always @(posedge clk) begin
        if (!rst_n) begin
            foreach (outstanding[rid])
                outstanding[rid].delete();
        end else begin
            if (cpl_valid)
                outstanding[cpl_rid].delete(cpl_tag);
            if (req_valid) begin
                if (outstanding.exists(req_rid) && outstanding[req_rid].exists(req_tag))
                    $error("PCIE tag 复用：rid=0x%0h tag=%0d 尚未完成", req_rid, req_tag);
                outstanding[req_rid][req_tag] = 1'b1;
            end
        end
    end
endmodule
```

### 9.2 覆盖模型

```systemverilog
class pcie_coverage extends uvm_subscriber #(pcie_tlp);
    `uvm_component_utils(pcie_coverage)

    pcie_tlp tr;
    bit [63:0] addr_sample;

    covergroup cg_tlp;
        option.per_instance = 1;

        cp_type: coverpoint tr.type {
            bins mrd    = {TLP_MRD};
            bins mwr    = {TLP_MWR};
            bins cfgr   = {TLP_CFGRD0, TLP_CFGRD1};
            bins cpl    = {TLP_CPL, TLP_CPLD};
            bins msg    = {TLP_MSG};
        }

        cp_len: coverpoint tr.len {
            bins one      = {1};
            bins small    = {[2:16]};
            bins medium   = {[17:256]};
            bins large    = {[257:1024]};
        }

        cp_4k: coverpoint addr_sample[11:0] {
            bins near_end   = {[3900:4095]};
            bins at_start   = {0};
            bins others     = default;
        }

        cp_status: coverpoint tr.status {
            bins sc  = {CPL_SC};
            bins ur  = {CPL_UR};
            bins ca  = {CPL_CA};
            bins crs = {CPL_CRS};
        }

        cx_type_len: cross cp_type, cp_len;
    endgroup

    function new(string name, uvm_component parent);
        super.new(name, parent);
        cg_tlp = new();
    endfunction

    virtual function void write(pcie_tlp t);
        tr = t;
        addr_sample = t.addr;
        cg_tlp.sample();
    endfunction
endclass
```

覆盖要点：

- TLP 类型 × 长度交叉是基础，必须覆盖 LP 大包与 1DW 小包
- 4 KB 边界附近的地址单独建 bin（这是最容易出 bug 的位置）
- Completion 的四种 Status 都要有人造出来，不能只测 SC
- LTSSM 状态与速率/宽度用独立 covergroup 采 `state × speed × width`
- 错误注入类覆盖（Bad TLP、Poison、ECRC 错）单独统计，不能混进功能覆盖

---

## 10. 测试场景清单

| 场景 | 激励 | 检查点 |
|------|------|--------|
| 基本枚举 | RC 从 Bus0 逐级扫描 | 配置读返回正确 ID、BAR 大小协商一致 |
| BAR 配置 | 写全 1 后读掩码 | 大小符合设计、64-bit BAR 成对、恢复原值 |
| 单次 DMA 读 | MRd 1DW ~ 1024DW | CplD 数据、Byte Count、Tag 匹配 |
| 突发 DMA 写 | 连续 MWr 至相邻地址 | 存储内容正确、无 Completion |
| 乱序 Completion | 多 Tag 并发请求 | 按 Tag 正确配对，不误判顺序 |
| 不支持请求 | 访问未实现 BAR / 非法 Type | 返回 UR，AER 置位符合严重度 |
| 配置错误 | 访问越界 offset | 返回 CA，不影响其他功能 |
| Poison 注入 | EP=1 的 MWr | 数据被丢弃、错误上报 |
| ECRC 错误 | TD=1 且 ECRC 错误 | 上报 Correctable/Uncorrectable（按实现） |
| Bad TLP 重传 | 注入 LCRC 错 | Nak + 重传，重传成功不上报 |
| Cpl 超时 | Completer 不返回 | 按配置 Range 触发，不写死延迟 |
| MSI-X | 配置 Table/PBA 并触发 | 向量号正确、mask 期间 Pending、解除后补发 |
| ASPM L1 | 空闲后进入 L1 | 退出延迟、期间 Non-Posted 不丢 |
| D3hot 恢复 | 写 PMCSR 进 D3hot 再回 D0 | 配置保留、内部状态复位、能重新 DMA |
| 热复位 / FLR | 触发 Hot Reset / FLR | 链路重训、功能级复位只影响本 Function |
| 升速失败回退 | 强制对端只支持低速率 | 回退到可工作速率，链路稳定 |
| 宽度降级 | 对端仅 x4 | 按 x4 工作，带宽与信用计算正确 |
| 性能 | 最大 MPS/MRRS + 多 Tag | 吞吐接近理论上限、无信用饥饿 |

---

## 11. 常见错误写法

| 写法 | 问题 | 正确做法 |
|------|------|---------|
| BAR 大小把属性位算进去 | 大小偏差 4 倍或 1 DW | 掩码先 `& ~0xF` |
| 64-bit BAR 只处理低 32 位 | 高地址映射错 | 成对读写 BARn/BARn+1 |
| 认为 Cpl 必须按序返回 | 多 Tag 并发下误报 | 按 Tag 配对 |
| 只判 `status == SC` | UR/CA 被当成正常数据 | 四种 Status 都建模 |
| Tag 按 8 bit 建模但未开 Extended Tag | 实际只回 5 bit，高位丢失 | 按 Capability 实际位宽建模 |
| 用固定延时判 Completion 超时 | 与设备配置的 Range 不符 | 按 Range 计算超时窗口 |
| MWr 也期待 Completion | 永远等不到，回归挂死 | Posted 不登记 |
| 未初始化地址读回强制为 0 | 掩盖 UR/RIS 行为 | 按 Completer 规则建模 |
| 只测 D0 | D3hot 恢复、FLR 问题漏检 | 电源状态与复位全组合 |
| LTSSM 只测 L0 | 升降速/降宽问题漏检 | 覆盖 Recovery 与降级路径 |
| 忽略 `EP`（Poison）位 | 脏数据被写进存储还判通过 | Poison TLP 必须丢弃并报错 |

---

## 12. 检查清单

**配置与枚举**

- [ ] Vendor/Device/Class ID 与设计一致
- [ ] BAR 大小、类型（32/64-bit、预取）与地址解码范围一致
- [ ] Capability 链表无越界、无循环
- [ ] Type0/Type1 配置请求的路由与总线号改写正确

**TLP**

- [ ] Non-Posted 全部有 Completion，Posted 全部无 Completion
- [ ] Tag 在完成前不复用（含 Extended Tag 位宽）
- [ ] CplD 的 Byte Count 与数据长度一致，支持 split
- [ ] 4 KB 边界、DW 对齐、First/Last BE 正确
- [ ] Poison 与 ECRC 行为符合实现

**链路**

- [ ] 上电、热复位、FLR 后都能重新训练到 L0
- [ ] lane 反转、极性反转、降宽、降速可正常工作
- [ ] Recovery 期间不误发 TLP

**流控**

- [ ] 三类信用独立计数，耗尽即停发
- [ ] InitFC1/InitFC2 完成前不发 TLP
- [ ] UpdateFC 后按增量发送，不超发

**错误与中断**

- [ ] Correctable / Non-Fatal / Fatal 分别可注入并正确上报
- [ ] AER 状态、掩码、严重度分别验证
- [ ] MSI/MSI-X 数量、向量映射、mask/Pending 行为正确

**覆盖率与 sign-off**

- [ ] TLP 类型 × 长度交叉覆盖完整
- [ ] Completion 四种 Status 均被触发
- [ ] 4 KB 边界、大包、小包都有 bin
- [ ] 错误注入场景单独统计并有通过记录
