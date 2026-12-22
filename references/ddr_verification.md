# DDR验证指南（DDR Verification）

## 概述

DDR（Double Data Rate） SDRAM是现代SoC中广泛使用的存储接口。本文档覆盖DDR/LPDDR/GDDR/HBM的验证要点。

## DDR家族

```
DDR演进
├── SDR (Single Data Rate)
├── DDR1 (DDR-200/266/333/400)
├── DDR2 (DDR2-400/533/667/800)
├── DDR3 (DDR3-800/1066/1333/1600/1866)
├── DDR4 (DDR4-2133/2400/2666/3200)
├── DDR5 (DDR5-4800/5200/6400)
│
├── LPDDR (Low Power DDR)
│   ├── LPDDR1/2/3
│   ├── LPDDR4（每 channel 16-bit DQ，常见为双 channel）
│   └── LPDDR5（每 channel 16-bit，另有 x32 封装形态）
│
├── GDDR (Graphics DDR)
│   ├── GDDR3/4/5/5X/6
│   └── 用于GPU
│
└── HBM (High Bandwidth Memory)
    ├── HBM1/2/3/3E
    └── 堆叠封装，3D互连
```

## DDR架构

```
DDR系统架构
├── DDR Controller
│   ├── AXI/APB接口
│   ├── 命令调度
│   ├── 刷新管理
│   └── PHY接口 (DFI)
│
├── DDR PHY
│   ├── 时钟驱动
│   ├── 数据对齐
│   └── 阻抗匹配
│
└── DDR Device
    ├── Bank Group
    ├── Bank
    ├── Row/Column
    └── DRAM Array
```

## DDR命令与时序

### 基本命令

```systemverilog
// DDR3/DDR4 命令编码：4 位 = {CS_n, RAS_n, CAS_n, WE_n}，低电平有效
// 注：DDR4 用 ACT_n（替代 A16）表示激活，ACT_n=0 即 ACT 命令
typedef enum bit [3:0] {
    MRS   = 4'b0000,  // 模式寄存器设置
    REF   = 4'b0001,  // 刷新
    PRE   = 4'b0010,  // 预充电（A10=1 时为 PREA，全 bank 预充电，编码相同）
    ACT   = 4'b0011,  // Row 激活
    WR    = 4'b0100,  // 写
    RD    = 4'b0101,  // 读
    NOP   = 4'b0111,  // 无操作
    DES   = 4'b1111   // Deselect（CS_n=1，忽略所有输入）
} ddr_cmd_e;
```

### 关键时序参数（DDR4）

| 参数 | 描述 | 典型值(DDR4-3200) |
|------|------|------------------|
| tCK | 时钟周期 | 0.625ns |
| tRCD | RAS到CAS延迟 | 13.75ns |
| tRP | 预充电时间 | 13.75ns |
| tCL | CAS读延迟 | 14.06ns |
| tCWL | CAS写延迟 | 11.25ns |
| tRAS | Row激活时间 | 33ns |
| tRC | 行周期时间 | 46.75ns |
| tRFC | 刷新周期 | 350ns |
| tREFI | 刷新间隔 | 7.8us |
| tRRD_S | 短行间延迟 | 3.75ns |
| tRRD_L | 长行间延迟 | 6.4ns |
| tCCD | CAS到CAS延迟 | 4 clocks |
| tWTR | 写到读延迟 | 2.5ns |
| tRTP | 读到预充电延迟 | 7.5ns |
| tWR | 写恢复时间 | 15ns |

### DDR Bank结构

```
DDR Bank寻址
├── Bank Group (BG)
├── Bank (B)
├── Row (R)
└── Column (C)

地址映射示例:
| Bank Group | Bank | Row | Column | Description    |
|-------------|------|-----|--------|----------------|
| 2 bits     | 2    | 16  | 10     | Bank x Row x Col|
```

## DDR验证架构

### DDR VIP使用

```verilog
// DDR验证环境
class ddr_vip_env extends uvm_env;
    `uvm_component_utils(ddr_vip_env)
    
    // DDR VIP
    ddr_vip_agent  ddr_agent;
    
    // DDR控制器
    axi_to_ddr_bridge  bridge;
    
    // Scoreboard
    ddr_scoreboard  sb;
    
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        
        ddr_agent = ddr_vip_agent::type_id::create("ddr_agent", this);
        bridge = axi_to_ddr_bridge::type_id::create("bridge", this);
        sb = ddr_scoreboard::type_id::create("sb", this);
        
        // 配置DDR VIP
        uvm_config_db #(ddr_vip_config)::set(this, "ddr_agent*", "cfg",
            ddr_config::type_id::create("cfg"));
    endfunction
    
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        bridge.axi_port.connect(sb.axi_export);
        ddr_agent.mon.connect(sb.ddr_export);
    endfunction
endclass
```

### DDR初始化序列

```verilog
// DDR初始化序列验证
class ddr_init_seq extends uvm_sequence;
    task body();
        // 等待时钟稳定
        #100us;
        
        // CKE使能
        send_cmd(CKE, 1);
        #10us;
        
        // Reset释放
        send_cmd(nRESET, 1);
        
        // MR2配置
        send_mrs(MR2, 'h0000);
        
        // MR3配置
        send_mrs(MR3, 'h0000);
        
        // MR1配置
        send_mrs(MR1, 'h0440);  // DLL使能
        
        // MR0配置
        send_mrs(MR0, 'h1000);  // BL8, CL=9
        
        // ZQ校准
        send_cmd(ZQ_START);
        wait(zq_calib_done);
        
        // 刷新使能
        enable_auto_refresh();
    endtask
endclass
```

## DDR验证检查点

### 1. 初始化验证

```systemverilog
module ddr_init_checker #(
    parameter int T_INIT_CYCLES = 200_000   // tINIT = 200us 换算成 clk 周期
) (
    input logic       clk,
    input logic       rst_n,
    input logic       CKE,
    input logic       init_done,            // 初始化完成标志（由 TB 维护）
    input logic [3:0] cmd                   // ddr_cmd_e 编码
);
    // 初始化完成前只允许 MRS / REF / NOP / DES
    property p_no_access_in_init;
        @(posedge clk) disable iff (!rst_n)
        !init_done |-> (cmd inside {4'b0000, 4'b0001, 4'b0111, 4'b1111});
    endproperty

    // 复位释放后 CKE 至少保持低 T_INIT_CYCLES 拍才允许拉高
    int unsigned cke_low_cnt;
    always @(posedge clk) begin
        if (!rst_n)         cke_low_cnt <= 0;
        else if (!CKE)      cke_low_cnt <= cke_low_cnt + 1;
    end

    property p_cke_after_tinit;
        @(posedge clk) disable iff (!rst_n)
        $rose(CKE) |-> (cke_low_cnt >= T_INIT_CYCLES);
    endproperty

    assert property (p_no_access_in_init) else $error("DDR: 初始化期间出现 ACT/PRE/RD/WR");
    assert property (p_cke_after_tinit)   else $error("DDR: CKE 拉高早于 tINIT");
endmodule
```

### 2. Bank管理验证

```systemverilog
module ddr_bank_checker #(
    parameter int BANKS = 16,
    parameter int T_RC  = 45    // 单位：clk 周期，按器件速率换算
) (
    input logic       clk,
    input logic       rst_n,
    input logic [3:0] cmd,
    input logic [3:0] bank
);
    // 每个 bank 距上次 ACT 的周期数（NBA 赋值保证断言读到的是"本次 ACT 之前"的值）
    int unsigned act_age[BANKS];
    always @(posedge clk) begin
        if (!rst_n) begin
            // 复位后视为"已满足 tRC"，避免第一次 ACT 误报
            for (int i = 0; i < BANKS; i++) act_age[i] <= T_RC;
        end else begin
            for (int i = 0; i < BANKS; i++) act_age[i] <= act_age[i] + 1;
            if (cmd == 4'b0011) act_age[bank] <= 0;   // ACT
        end
    end

    // 同一 bank 两次 ACT 的间隔必须 ≥ tRC
    property p_act_spacing;
        @(posedge clk) disable iff (!rst_n)
        (cmd == 4'b0011) |-> (act_age[bank] >= T_RC);
    endproperty

    assert property (p_act_spacing) else $error("DDR: 同 bank 的 ACT 间隔小于 tRC");
endmodule
```

> 补充检查点（用状态位或 scoreboard 判断）：bank 已 active 时再次 ACT 必须报错（需先 PRE）；同时打开的 bank 数不得超过器件限制；不同 bank 的 ACT 间隔需满足 tRRD_L / tRRD_S。

### 3. 刷新验证

```systemverilog
module ddr_refresh_checker #(
    parameter int T_REFI = 7800,   // tREFI = 7.8us 换算成 clk 周期
    parameter int T_RFC  = 350     // 刷新窗口 tRFC 换算成 clk 周期
) (
    input logic       clk,
    input logic       rst_n,
    input logic [3:0] cmd
);
    int unsigned since_ref;
    always @(posedge clk) begin
        if (!rst_n)              since_ref <= 0;
        else if (cmd == 4'b0001) since_ref <= 0;   // REF
        else                     since_ref <= since_ref + 1;
    end

    // 两次刷新间隔不得超过 tREFI（超时即报，比 ##[0:$] 的活性检查更容易定位）
    property p_refresh_deadline;
        @(posedge clk) disable iff (!rst_n)
        (since_ref >= T_REFI) |-> (cmd == 4'b0001);
    endproperty

    // REF 之后 tRFC 窗口内只允许 REF/NOP/DES（窗口取 T_RFC+1 拍为保守值）
    property p_no_access_in_trfc;
        @(posedge clk) disable iff (!rst_n)
        (since_ref <= T_RFC) |-> (cmd inside {4'b0001, 4'b0111, 4'b1111});
    endproperty

    assert property (p_refresh_deadline)  else $error("DDR: 超过 tREFI 未刷新");
    assert property (p_no_access_in_trfc) else $error("DDR: tRFC 窗口内出现 ACT/PRE/RD/WR");
endmodule
```

### 4. 读写字验证

> 写数据眼图、读数据捕获属于 PHY 层面（DQ/DQS 时序与速率、PCB 走线强相关），
> 不适合在 RTL 级用 SVA 检查，应在 PHY 行为模型或门级 + SDF 仿真中验证。检查点：

- [ ] 写窗口：DQ 相对 DQS 的建立/保持满足 tDQSQ / tQH
- [ ] 读窗口：控制器采样点位于 DQS 窗口中心（tDQSCK / tDQS2DQ）
- [ ] 写数据与 WSTRB（DM）对齐，字节使能正确
- [ ] 读返回数据与 scoreboard 期望值逐拍比对（数据正确性靠 scoreboard，不靠 SVA）

## DDR边界测试

### 地址边界

```verilog
// DDR地址边界测试
class ddr_addr_boundary_test extends uvm_sequence;
    bit [31:0] boundary_addrs[] = '{
        32'h0000_0000,  // Row 0
        32'h0001_0000,  // Row 1
        32'h0002_0000,  // Row 2
        32'h1000_0000,  // Bank切换
        32'hFFFF_FFFF   // 最大地址
    };
    
    task body();
        foreach (boundary_addrs[i]) begin
            // 激活该地址对应行
            `uvm_do_with(act_req, {
                act_req.bank == boundary_addrs[i][BANK_BITS];
                act_req.row == boundary_addrs[i][ROW_BITS];
            })
            
            // 读写测试
            `uvm_do_with(wr_req, { wr_req.row == boundary_addrs[i][ROW_BITS]; })
            `uvm_do_with(rd_req, { rd_req.row == boundary_addrs[i][ROW_BITS]; })
            
            // 预充电
            `uvm_do_with(pre_req, { pre_req.bank == boundary_addrs[i][BANK_BITS]; })
        end
    endtask
endclass
```

### 时序边界

```verilog
// tRCD边界测试
class ddr_trcd_boundary_test extends uvm_sequence;
    // tRCD最小值测试
    task test_trcd_min();
        send_act(bank, row, 0);      // 激活
        #0.1ns;                      // tRCD - epsilon
        send_rd(bank, col);          // 应该失败
    endtask
    
    // tRCD满足测试
    task test_trcd_ok();
        send_act(bank, row, tRCD);   // 满足tRCD
        send_rd(bank, col);          // 应该成功
    endtask
    
    // tRP边界测试
    task test_trp_boundary();
        send_pre(bank, 0);           // 立即预充电
        send_act(bank, row, 0);      // 应该等待tRP
    endtask
endclass
```

### 数据边界

```verilog
// DDR数据边界测试
class ddr_data_pattern_test extends uvm_sequence;
    bit [31:0] patterns[] = '{
        32'h0000_0000,  // 全0
        32'hFFFF_FFFF,  // 全1
        32'h5555_5555,  // 0101...
        32'hAAAA_AAAA,  // 1010...
        32'hFFFF_0000,  // 高低位不同
        32'h0000_FFFF,  // 低高低位不同
        32'hA5A5_A5A5,  // 混合格式
        32'h5A5A_5A5A   // 互补格式
    };
endclass
```

## DDR低功耗验证

### DDR功耗状态

```
DDR功耗状态机
                ┌─────────┐
                │ Activity│
                └────┬────┘
         ┌──────────┼──────────┐
         ▼          ▼          ▼
    ┌────────┐ ┌────────┐ ┌────────┐
    │Active  │ │Idle    │ │Self-   │
    │(ACT)   │ │(IDLE)  │ │Refresh │
    └────────┘ └────┬───┘ └────────┘
         │          │         ▲
         │    ┌─────┴────┐    │
         │    ▼          ▼    │
         │ ┌──────┐ ┌────────┐│
         │ │Power │ │Deep    ││
         │ │Down  │ │Power   ││
         │ │(PD)  │ │Down    ││
         │ └──────┘ └────────┘│
         │    ( DPD )         │
         └────────────────────┘
```

### 功耗状态切换验证

```verilog
// 功耗状态切换测试
class ddr_power_state_test extends uvm_sequence;
    
    // Active到IDLE切换
    task test_active_to_idle();
        send_act(bank, row);
        #tRAS;
        send_pre(bank);
        // 验证进入IDLE状态
    endtask
    
    // IDLE到Power Down
    task test_idle_to_powerdown();
        // 进入IDLE
        wait_idle_state();
        send_cmd(PD_ENTER);
        #10us;
        // CKE必须拉低
        assert(CKE == 0);
        send_cmd(PD_EXIT);
        #tXP;
        assert(CKE == 1);
    endtask
    
    // IDLE到Self Refresh
    task test_idle_to_selfref();
        wait_idle_state();
        send_cmd(SREF_ENTER);
        #10us;
        assert(CKE == 0);
        send_cmd(SREF_EXIT);
        #tCKESR;
        assert(CKE == 1);
    endtask
endclass
```

## DDR验证Checklist

### 初始化
- [ ] 时钟稳定后CKE使能
- [ ] MR寄存器配置正确
- [ ] ZQ校准完成
- [ ] 初始刷新执行

### 基本功能
- [ ] Row激活/预充电
- [ ] 单次读写
- [ ] 突发读写
- [ ] 读写切换

### 时序
- [ ] tRCD时序
- [ ] tRP时序
- [ ] tRAS时序
- [ ] tRC时序
- [ ] tRRD时序

### 协议
- [ ] Bank管理
- [ ] 刷新机制
- [ ] 模式寄存器设置
- [ ] 错误检测/纠正

### 边界
- [ ] 地址边界
- [ ] 时序边界
- [ ] 数据边界
- [ ] 功耗状态切换

### 性能
- [ ] 带宽测试
- [ ] 延迟测试
- [ ] 跨Bank访问
- [ ] 跨Row访问

## 总结

DDR验证核心要点：

1. **理解JEDEC规范** - 时序参数、命令协议、功耗状态
2. **验证初始化** - 严格按照规范序列
3. **测试Bank管理** - 激活/预充电/刷新
4. **边界条件** - tRCD、tRP、tRAS等临界值
5. **功耗验证** - Power Down、Self Refresh状态切换
