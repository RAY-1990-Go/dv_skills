# AMBA协议验证指南（AMBA Verification）

## 概述

AMBA（Advanced Microcontroller Bus Architecture）是ARM公司定义的片上互连标准。本文档覆盖APB、AHB、AXI等主要AMBA协议的验证要点。

## AMBA协议家族

```
AMBA协议演进
├── APB (Advanced Peripheral Bus)
│   ├── 简单、低功耗
│   └── 用于外设配置接口
│
├── AHB (Advanced High-performance Bus)
│   ├── 高性能、同步总线
│   └── 用于处理器和DMA
│
├── AXI (Advanced eXtensible Interface)
│   ├── 高性能、非阻塞
│   └── 现代SoC互连标准
│
├── ACE (AXI Coherency Extensions)
│   ├── 缓存一致性
│   └── 用于多核系统
│
└── CHI (Coherent Hub Interface)
    ├── 层次化、复杂
    └── 最新一代互连
```

## APB协议验证

### APB信号

| Signal | Direction | Description |
|--------|-----------|-------------|
| PCLK | Input | 时钟 |
| PRESETn | Input | 复位（低有效） |
| PSELx | Input | 选择信号 |
| PENABLE | Input | 使能信号 |
| PADDR[31:0] | Input | 地址 |
| PPROT[2:0] | Input | 保护类型（APB4） |
| PWRITE | Input | 写/读控制 |
| PSTRB[3:0] | Input | 字节使能（APB4） |
| PWDATA[31:0] | Input | 写数据 |
| PRDATA[31:0] | Output | 读数据 |
| PREADY | Output | 准备信号（APB3+） |
| PSLVERR | Output | 错误响应（APB3+） |

### APB验证检查点

APB 时序要点：setup phase（PSEL 高、PENABLE 低，恰好一拍）→ access phase（PENABLE 拉高，直到 PREADY 为高）。下面的检查器把规则写成可执行的 `assert property`：

```systemverilog
module apb_protocol_checker (
    input logic        PCLK,
    input logic        PRESETn,
    input logic        PSELx,
    input logic        PENABLE,
    input logic        PWRITE,
    input logic        PREADY,
    input logic        PSLVERR,
    input logic [31:0] PADDR,
    input logic [31:0] PWDATA
);
    // setup phase：PSEL 拉高当拍 PENABLE 必须为低
    property p_setup_phase;
        @(posedge PCLK) disable iff (!PRESETn)
        $rose(PSELx) |-> !PENABLE;
    endproperty

    // setup 的下一拍必须进入 access phase（PENABLE 拉高）
    property p_setup_to_access;
        @(posedge PCLK) disable iff (!PRESETn)
        (PSELx && !PENABLE) |=> (PSELx && PENABLE);
    endproperty

    // access phase 等待期间 PSEL/PENABLE 不得撤销
    property p_access_hold;
        @(posedge PCLK) disable iff (!PRESETn)
        (PSELx && PENABLE && !PREADY) |=> (PSELx && PENABLE);
    endproperty

    // 等待 PREADY 期间地址与写数据必须保持稳定
    property p_addr_data_stable;
        @(posedge PCLK) disable iff (!PRESETn)
        (PSELx && PENABLE && !PREADY) |=> $stable({PADDR, PWRITE, PWDATA});
    endproperty

    // PSLVERR 只在最后一拍（PREADY 为高）有效
    property p_slverr_last_beat;
        @(posedge PCLK) disable iff (!PRESETn)
        PSLVERR |-> PREADY;
    endproperty

    assert property (p_setup_phase)      else $error("APB: setup phase 中 PENABLE 不得为高");
    assert property (p_setup_to_access)  else $error("APB: setup 之后未进入 access phase");
    assert property (p_access_hold)      else $error("APB: access phase 中 PSEL/PENABLE 被撤销");
    assert property (p_addr_data_stable) else $error("APB: 等待 PREADY 期间地址/数据变化");
    assert property (p_slverr_last_beat) else $error("APB: PSLVERR 在非最后一拍有效");
endmodule
```

### APB验证测试点

```markdown
## APB验证checklist

### 基本功能
- [ ] 单次写事务
- [ ] 单次读事务
- [ ] 连续读写操作
- [ ] PSEL/PENABLE时序

### 边界条件
- [ ] 最大地址边界
- [ ] 最小地址边界
- [ ] PSTRB所有组合

### 错误场景
- [ ] 无PREADY超时（APB3+）
- [ ] PSLVERR响应

### 时序验证
- [ ] Setup phase最小一个周期
- [ ] 访问phase可延长
```

## AHB协议验证

### AHB信号

| Signal | Driver | Description |
|--------|--------|-------------|
| HCLK | 时钟 | 全局时钟 |
| HRESETn | 复位 | 全局复位（低有效） |
| HADDR[31:0] | Master | 地址 |
| HTRANS[1:0] | Master | 传输类型 |
| HWRITE | Master | 写/读控制 |
| HSIZE[2:0] | Master | 每拍字节数 |
| HBURST[2:0] | Master | 突发类型 |
| HPROT[3:0] | Master | 保护类型 |
| HWDATA[31:0] | Master | 写数据（写传输数据 phase） |
| HRDATA[31:0] | Slave | 读数据 |
| HREADY | Slave | 传输完成指示（高=完成） |
| HRESP | Slave | 响应类型（0=OKAY，1=ERROR，AHB5 增加 EXOKAY） |

### HTRANS类型

```verilog
typedef enum bit [1:0] {
    IDLE    = 2'b00,   // 空闲
    BUSY    = 2'b01,   // 忙（突发中）
    NONSEQ  = 2'b10,   // 非顺序传输
    SEQ     = 2'b11    // 顺序传输（突发中）
} htrans_e;
```

### AHB突发类型

```verilog
typedef enum bit [2:0] {
    SINGLE  = 3'b000,  // 单次传输
    INCR    = 3'b001,  // 增量突发
    WRAP4   = 3'b010,  // 4拍回环突发
    INCR4   = 3'b011,  // 4拍增量突发
    WRAP8   = 3'b100,  // 8拍回环突发
    INCR8   = 3'b101,  // 8拍增量突发
    WRAP16  = 3'b110,  // 16拍回环突发
    INCR16  = 3'b111   // 16拍增量突发
} hburst_e;
```

### AHB验证检查点

```systemverilog
module ahb_protocol_checker (
    input logic        HCLK,
    input logic        HRESETn,
    input logic        HREADY,
    input logic        HRESP,
    input logic [1:0]  HTRANS,
    input logic        HWRITE,
    input logic [2:0]  HSIZE,
    input logic [2:0]  HBURST,
    input logic [31:0] HADDR
);
    // 等待周期内地址与控制信号必须保持稳定（地址 phase 被延长）
    property p_addr_ctrl_stable;
        @(posedge HCLK) disable iff (!HRESETn)
        (!HREADY && HTRANS != 2'b00) |=> $stable({HADDR, HTRANS, HWRITE, HSIZE, HBURST});
    endproperty

    // ERROR 响应必须持续两拍：ERROR 当拍 HREADY 必须为低
    property p_error_two_cycle;
        @(posedge HCLK) disable iff (!HRESETn)
        HRESP |-> !HREADY;
    endproperty

    // WRAP4 + WORD 时起始地址必须 4 字对齐（HADDR[3:0] == 0）
    property p_wrap4_alignment;
        @(posedge HCLK) disable iff (!HRESETn)
        (HTRANS inside {2'b10, 2'b11}) && (HBURST == 3'b010) && (HSIZE == 3'b010)
            |-> (HADDR[3:0] == 4'h0);
    endproperty

    assert property (p_addr_ctrl_stable) else $error("AHB: 等待周期内地址/控制信号变化");
    assert property (p_error_two_cycle)  else $error("AHB: ERROR 响应未保持两拍");
    assert property (p_wrap4_alignment)  else $error("AHB: WRAP4 起始地址未按 4 字对齐");
endmodule
```

### AHB验证测试用例

```verilog
// AHB基本测试序列
class ahb_basic_test extends uvm_sequence;
    task body();
        // SINGLE传输
        single_read_write();
        
        // 增量突发
        incr_burst_test();
        
        // 回环突发
        wrap_burst_test();
        
        // 错误响应
        error_response_test();
    endtask
    
    task single_read_write();
        `uvm_do_with(req, {
            req.trans == NONSEQ;
            req.burst == SINGLE;
            req.write == 1;
            req.size == WORD;
        })
    endtask
    
    task incr_burst_test();
        `uvm_do_with(req, {
            req.trans == NONSEQ;
            req.burst == INCR4;
            req.len == 4;
            req.write == 1;
        })
    endtask
endclass
```

## AXI协议验证（重点）

### AXI通道

```
AXI架构
├── 写地址通道 (AW)
├── 写数据通道 (W)
├── 写响应通道 (B)
├── 读地址通道 (AR)
└── 读数据通道 (R)
```

### AXI信号定义

**全局信号**

| Signal | Description |
|--------|-------------|
| ACLK | 时钟 |
| ARESETn | 复位（低有效） |

**写地址通道**

| Signal | Width | Description |
|--------|-------|-------------|
| AWID | 4 | 事务 ID |
| AWADDR | 32 | 地址 |
| AWLEN | AXI4:8 / AXI3:4 | 突发长度（实际拍数 = AWLEN + 1） |
| AWSIZE | 3 | 每拍字节数（2^AWSIZE） |
| AWBURST | 2 | 突发类型 |
| AWLOCK | AXI4:1 / AXI3:2 | 锁类型 |
| AWCACHE | 4 | 缓存属性 |
| AWPROT | 3 | 保护属性 |
| AWQOS | 4 | QoS |
| AWVALID | 1 | 地址有效 |
| AWREADY | 1 | 地址准备好 |

**写数据通道**

| Signal | Width | Description |
|--------|-------|-------------|
| WID | 4 | 数据 ID（仅 AXI3 有，AXI4 已移除） |
| WDATA | 32 | 写数据 |
| WSTRB | 4 | 字节使能 |
| WLAST | 1 | 最后一拍 |
| WVALID | 1 | 数据有效 |
| WREADY | 1 | 数据准备好 |

**写响应通道**

| Signal | Width | Description |
|--------|-------|-------------|
| BID | 4 | 响应 ID（与 AWID 对应） |
| BRESP | 2 | 响应类型 |
| BVALID | 1 | 响应有效 |
| BREADY | 1 | 响应准备好 |

> 版本差异：AXI3 有 `WID`、`AWLEN` 为 4bit、`AWLOCK` 为 2bit；AXI4 无 `WID`、`AWLEN` 为 8bit、`AWLOCK` 为 1bit。写测试前先确认 DUT 的 AXI 版本。

### AXI突发类型

```systemverilog
typedef enum bit [1:0] {
    FIXED   = 2'b00,  // 固定突发
    INCR    = 2'b01,  // 增量突发
    WRAP    = 2'b10   // 回环突发
} axi_burst_e;
```

**AWSIZE 编码**

| Value | Bytes per beat |
|-------|----------------|
| 000 | 1 |
| 001 | 2 |
| 010 | 4 |
| 011 | 8 |
| 100 | 16 |
| 101 | 32 |
| 110 | 64 |
| 111 | 128 |

### AXI验证重点

把协议规则写成能跑的 SVA，比背条款有效。下面是一个可直接例化的 AXI4 检查器（写通道简化为单 outstanding），覆盖握手保持、地址对齐、WRAP 长度、WLAST 位置：

```systemverilog
module axi_protocol_checker #(
    parameter int ADDR_W = 32
) (
    input logic              ACLK,
    input logic              ARESETn,
    input logic              AWVALID,
    input logic              AWREADY,
    input logic [ADDR_W-1:0] AWADDR,
    input logic [7:0]        AWLEN,
    input logic [2:0]        AWSIZE,
    input logic [1:0]        AWBURST,
    input logic              WVALID,
    input logic              WREADY,
    input logic              WLAST,
    input logic              BVALID,
    input logic              BREADY,
    input logic              ARVALID,
    input logic              ARREADY
);
    // ---- 1. 握手：VALID 拉高后不得撤销，直到 READY 为高 ----
    property p_aw_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn) (AWVALID && !AWREADY) |=> AWVALID;
    endproperty

    property p_w_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn) (WVALID && !WREADY) |=> WVALID;
    endproperty

    property p_b_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn) (BVALID && !BREADY) |=> BVALID;
    endproperty

    property p_ar_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn) (ARVALID && !ARREADY) |=> ARVALID;
    endproperty

    // ---- 2. 地址对齐：所有突发（含 FIXED）都要求按 size 对齐 ----
    property p_aw_addr_aligned;
        @(posedge ACLK) disable iff (!ARESETn)
        AWVALID |-> ((AWADDR & ((1 << AWSIZE) - 1)) == 0);
    endproperty

    // ---- 3. WRAP 只能是 2/4/8/16 拍，对应 AWLEN = 1/3/7/15 ----
    property p_aw_wrap_len;
        @(posedge ACLK) disable iff (!ARESETn)
        (AWVALID && AWBURST == 2'b10) |-> (AWLEN inside {8'd1, 8'd3, 8'd7, 8'd15});
    endproperty

    // ---- 4. WLAST 只能出现在 burst 最后一拍 ----
    logic [7:0]  awlen_q;   // 地址握手时锁存本笔突发长度
    int unsigned wbeat;     // 已完成的写拍数

    always_ff @(posedge ACLK or negedge ARESETn) begin
        if (!ARESETn) begin
            awlen_q <= '0;
            wbeat   <= 0;
        end else begin
            if (AWVALID && AWREADY) awlen_q <= AWLEN;
            if (WVALID  && WREADY)  wbeat   <= WLAST ? 0 : wbeat + 1;
        end
    end

    property p_wlast_position;
        @(posedge ACLK) disable iff (!ARESETn)
        (WVALID && WREADY) |-> (WLAST == (wbeat == awlen_q));
    endproperty

    assert property (p_aw_valid_stable) else $error("AXI: AWVALID 在 AWREADY 前被撤销");
    assert property (p_w_valid_stable)  else $error("AXI: WVALID 在 WREADY 前被撤销");
    assert property (p_b_valid_stable)  else $error("AXI: BVALID 在 BREADY 前被撤销");
    assert property (p_ar_valid_stable) else $error("AXI: ARVALID 在 ARREADY 前被撤销");
    assert property (p_aw_addr_aligned) else $error("AXI: AWADDR 未按 AWSIZE 对齐");
    assert property (p_aw_wrap_len)     else $error("AXI: WRAP 突发长度非法");
    assert property (p_wlast_position)  else $error("AXI: WLAST 位置错误");
endmodule
```

**四个常见错误写法（务必避免）**：

| 错误写法 | 问题 |
|---------|------|
| `AWVALID \|-> ##[0:$] AWREADY` | 只说明"最终会握手"，既不检查 VALID 保持，也无法定位违例拍 |
| `WVALID && WLAST \|-> WLAST` | 恒为真（同义反复），等于没写 |
| 地址对齐对 FIXED 突发豁免 | AXI 要求所有突发类型地址都按 size 对齐，FIXED 只是每拍地址不变 |
| `AWLEN inside {1,2,4,8,16}` | `AWLEN` 是"拍数-1"，WRAP2/4/8/16 应为 1/3/7/15 |

### AXI验证测试用例

> 示例沿用 `uvm_do_with` 宏（UVM 1.2 起 deprecated，IEEE 1800.2 已移除）；新环境建议把 sequence 写作 `class axi_seq extends uvm_sequence #(axi_transaction)`，并用 `start_item/finish_item` 显式控制。

```verilog
// AXI验证测试序列
class axi_vip_seq extends uvm_sequence;
    
    // 1. 基本读写测试
    task basic_rw_test();
        // 单次写
        `uvm_do_with(wr_req, {
            wr_req.addr == 'h1000;
            wr_req.len == 0;
            wr_req.size == 2;
            wr_req.burst == INCR;
        })
        
        // 单次读
        `uvm_do_with(rd_req, {
            rd_req.addr == 'h1000;
            rd_req.len == 0;
        })
    endtask
    
    // 2. 突发传输测试
    task burst_test();
        // INCR4突发
        `uvm_do_with(wr_req, {
            wr_req.addr == 'h1000;
            wr_req.len == 3;  // 4拍
            wr_req.size == 2; // 4字节
            wr_req.burst == INCR;
        })
        
        // WRAP4突发
        `uvm_do_with(wr_req, {
            wr_req.addr == 'h1000;
            wr_req.len == 3;
            wr_req.size == 2;
            wr_req.burst == WRAP;
        })
    endtask
    
    // 3. Outstanding测试
    task outstanding_test();
        // 发送多个不相关的读请求
        fork
            `uvm_do_with(rd_req, { rd_req.addr == 'h1000; rd_req.id == 0; })
            `uvm_do_with(rd_req, { rd_req.addr == 'h2000; rd_req.id == 1; })
            `uvm_do_with(rd_req, { rd_req.addr == 'h3000; rd_req.id == 2; })
        join
    endtask
    
    // 4. 边界测试
    task boundary_test();
        // 4KB边界测试
        `uvm_do_with(wr_req, {
            wr_req.addr == 'h0FFC;  // 接近4KB边界
            wr_req.len == 3;
            wr_req.burst == INCR;
        })
    endtask
    
    // 5. 错误注入测试
    task error_injection_test();
        // 写非法地址
        `uvm_do_with(wr_req, {
            wr_req.addr == 'hFFFF_0000; // 非法地址
            wr_req.len == 0;
        })
        
        // 检查错误响应
        get_response(rsp);
        assert(rsp.resp inside {SLVERR, DECERR});
    endtask
endclass
```

### AXI响应类型

```verilog
// AXI响应编码
typedef enum bit [1:0] {
    OKAY   = 2'b00,   // 正常成功
    EXOKAY = 2'b01,   // Exclusive成功
    SLVERR = 2'b10,   // 从机错误
    DECERR = 2'b11    // 解码错误
} axi_resp_e;
```

### AXI ID约束

- `AWID` 与 `ARID` 各自独立编号，读响应与写响应互不影响
- 同一 ID 的响应顺序必须与请求顺序一致；不同 ID 之间可以乱序返回
- **AXI3**：`WID` 必须与本笔写数据对应的 `AWID` 相同；**AXI4** 已删除 `WID`，写数据通道不带 ID
- `BID` 必须等于对应的 `AWID`，`RID` 必须等于对应的 `ARID`
- 多 outstanding 场景下 ID 与数据的配对关系建议用 scoreboard 按 ID 排队比对，SVA 很难直接表达

## AMBA验证Checklist

### APB验证
- [ ] Setup/Access phase时序
- [ ] PWRITE/PREAD信号
- [ ] PSTRB字节使能
- [ ] PREADY延长（APB3+）
- [ ] PSLVERR错误响应（APB3+）

### AHB验证
- [ ] HTRANS传输类型
- [ ] 突发传输连续性
- [ ] HREADY响应时序
- [ ] HRESP错误响应
- [ ] 边界地址对齐

### AXI验证
- [ ] VALID/READY握手
- [ ] 地址对齐
- [ ] 突发长度/尺寸
- [ ] WLAST信号
- [ ] 响应顺序
- [ ] 事务ID一致性
- [ ] 4KB边界
- [ ] Outstanding/Outstanding
- [ ] Exclusive访问
- [ ] 错误响应处理

## 总结

AMBA验证核心要点：

1. **理解协议** - 时序图、信号定义、约束条件
2. **验证时序** - 握手协议、边界条件
3. **覆盖驱动** - 覆盖模型设计、覆盖率收敛
4. **错误注入** - 协议错误、边界错误
5. **系统集成** - 多Master/Slave互连验证
