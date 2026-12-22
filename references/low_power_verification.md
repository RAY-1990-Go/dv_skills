# 低功耗验证指南（Low Power Verification）

## 概述

低功耗设计是现代芯片设计的重要考量。本文档介绍常见的低功耗设计技术和验证方法。

## 低功耗设计技术

### 功耗类型

| 类型 | 描述 | 降低方法 |
|------|------|---------|
| 动态功耗 | 开关活动和充放电 | 时钟门控、频率调节 |
| 短路功耗 | NMOS/PMOS短暂导通 | 减少transition time |
| 泄漏功耗 | 亚阈值/栅极泄漏 | 多阈值、功率门控 |
| IO功耗 | 外部接口 | 低电压IO |

### 主要低功耗技术

```
低功耗技术
├── 多电压设计 (Multi-Voltage)
│   ├── 电压域划分
│   └── 电压调节 (DVFS)
│
├── 逻辑门控 (Clock Gating)
│   ├── 组合门控
│   └── 时序门控
│
├── 功率门控 (Power Gating)
│   ├── 浅睡眠
│   └── 深睡眠
│
├── 存储器优化
│   ├── 多个bank
│   └── 门控clock/ power
│
└── 版图优化
    ├── 单元布局
    └── 互连优化
```

## 低功耗架构

### 电压域划分

```
典型SoC电压域
├── VDD_CPU (0.8V - 1.2V)
│   └── CPU cores
├── VDD_GPU (0.7V - 1.0V)
│   └── GPU
├── VDD_LOGIC (1.0V)
│   └── 数字逻辑
├── VDD_MEM (1.2V)
│   └── 存储器
└── VDD_IO (3.3V/1.8V)
    └── I/O接口
```

### 电源关断架构

```
Power Domain架构
┌─────────────────────────────────────┐
│ Always-On Domain (VDD_AON)          │
│  ├── Always-on logic                │
│  ├── Retention registers            │
│  └── Wake-up logic                  │
├─────────────────────────────────────┤
│ Switchable Domain (VDD_SW)          │
│  ├── Main logic                     │
│  ├── Retention registers            │
│  └── Isolation cells               │
└─────────────────────────────────────┘
         │              │
         ▼              ▼
    ┌────────┐    ┌────────┐
    │Switch  │    │Switch  │
    │(ON/OFF)│    │(ON/OFF)│
    └────────┘    └────────┘
```

## UPF/CPF功耗意图描述

### UPF基本概念

```upf
# UPF 示例（语法以 IEEE 1801 / UPF 2.1 为准）
set_design top

# 1. 划分电源域
create_power_domain PD_TOP
create_power_domain PD_CPU -elements {u_cpu}

# 2. 声明电源端口与电源网络
create_supply_port VDD
create_supply_port VDD_SW
create_supply_port VSS

create_supply_net VDD    -domain PD_TOP
create_supply_net VDD_SW -domain PD_CPU
create_supply_net VSS    -domain PD_TOP

connect_supply_net VDD    -ports {VDD}
connect_supply_net VDD_SW -ports {VDD_SW}
connect_supply_net VSS    -ports {VSS}

# 3. 指定每个域的主电源/地
set_domain_supply_net PD_TOP -primary_power_net VDD    -primary_ground_net VSS
set_domain_supply_net PD_CPU -primary_power_net VDD_SW -primary_ground_net VSS

# 4. 电源开关（header switch）：sleep=1 时关断
create_power_switch SW_CPU \
    -domain PD_CPU \
    -input_supply_port  {vin  VDD} \
    -output_supply_port {vout VDD_SW} \
    -control_port       {sleep CPU_PWRON} \
    -on_state  {on_state  vin {!sleep}} \
    -off_state {off_state    {sleep}}

# 5. 隔离单元（关断域的输出在断电期间钳位到 0）
set_isolation ISO_CPU -domain PD_CPU \
    -isolation_power_net VDD -isolation_ground_net VSS \
    -clamp_value 0 -applies_to outputs

set_isolation_control ISO_CPU -domain PD_CPU \
    -isolation_signal CPU_ISO -isolation_sense high -location self

# 6. 保持寄存器（断电前 save，上电后 restore）
set_retention RET_CPU -domain PD_CPU \
    -retention_power_net VDD -retention_ground_net VSS

set_retention_control RET_CPU -domain PD_CPU \
    -save_signal    {CPU_SAVE high} \
    -restore_signal {CPU_RESTORE high}
```

**常见错误写法（以下都不是合法 UPF 命令）**：

| 错误写法 | 正确做法 |
|---------|---------|
| `create_power_domain -name PD_CPU -domain top` | `create_power_domain PD_CPU -elements {...}`，域通过 `-elements`/层级隐含 |
| `associate_power_supply -power ... -ground ... -domain ...` | `set_domain_supply_net <domain> -primary_power_net ... -primary_ground_net ...` |
| `create_power_switch ... -on_state {ON_STATE VDD_CPU -lib_cell AON}` | `-on_state {on_state <input_port> {<条件>}}`，开关本身由 `-lib_cell` 或综合阶段绑定 |

## 低功耗验证要点

### 1. 功耗状态机（PSM）验证

```systemverilog
// 功耗状态枚举
typedef enum bit [2:0] {
    PSTATE_ACTIVE  = 3'b000,
    PSTATE_IDLE    = 3'b001,
    PSTATE_RET     = 3'b010,  // Retention
    PSTATE_PD      = 3'b100,  // Power Down
    PSTATE_SREF    = 3'b111   // Self Refresh
} power_state_e;
```

```systemverilog
module psm_checker (
    input logic         clk,
    input logic         rst_n,
    input power_state_e state,
    input logic         idle_req        // 进入 IDLE 的请求
);
    // 收到 idle 请求后，下一拍必须离开 ACTIVE
    property p_active_to_idle;
        @(posedge clk) disable iff (!rst_n)
        (state == PSTATE_ACTIVE) && idle_req |=> (state != PSTATE_ACTIVE);
    endproperty

    // 禁止 ACTIVE 直接跳 POWER_DOWN（必须先经 IDLE/RET）
    property p_no_active_to_pd;
        @(posedge clk) disable iff (!rst_n)
        ($past(state) == PSTATE_ACTIVE) |-> (state != PSTATE_PD);
    endproperty

    assert property (p_active_to_idle)  else $error("LP: idle 请求后仍在 ACTIVE");
    assert property (p_no_active_to_pd) else $error("LP: ACTIVE 直接跳 POWER_DOWN");
endmodule
```

### 2. Isolation Cell验证

检查点：

- [ ] 关断域的所有输出都插入了 isolation cell（UPF/lint 静态检查）
- [ ] 隔离使能先于断电、撤销晚于上电，避免输出悬空与毛刺
- [ ] 钳位值（clamp value）符合协议要求（例如 AXI 的 VALID 应钳 0）
- [ ] 隔离控制信号本身来自 always-on 域

```systemverilog
module isolation_checker (
    input logic       clk,
    input logic       rst_n,
    input logic       power_enable,   // 1 = 域已上电
    input logic       iso_en,         // 隔离使能
    input logic [7:0] iso_out,        // 被隔离的输出
    input logic [7:0] iso_value       // 钳位值
);
    // 断电或隔离使能期间，输出必须等于钳位值
    property p_iso_clamp;
        @(posedge clk) disable iff (!rst_n)
        (!power_enable || iso_en) |=> (iso_out == iso_value);
    endproperty

    assert property (p_iso_clamp) else $error("LP: 断电/隔离期间输出未钳位到设定值");
endmodule
```

### 3. Retention寄存器验证

检查点：

- [ ] save 必须在域断电之前完成（先 save 再 power off）
- [ ] restore 必须在域上电稳定之后才拉起
- [ ] 保留寄存器在 save/restore 前后值一致（用 RAL backdoor 读写比对）
- [ ] 非保留寄存器断电后应回到复位值

```systemverilog
module retention_checker (
    input logic clk,
    input logic rst_n,
    input logic save_req,     // 进入 Retention 请求
    input logic restore_req,  // 退出 Retention 请求
    input logic save,
    input logic restore,
    input logic save_done
);
    // save 请求下一拍必须拉起 save
    property p_save_after_req;
        @(posedge clk) disable iff (!rst_n)
        save_req |=> save;
    endproperty

    // restore 之前必须已完成 save
    property p_restore_requires_save;
        @(posedge clk) disable iff (!rst_n)
        restore_req |-> save_done;
    endproperty

    assert property (p_save_after_req)        else $error("LP: save 请求未拉起 save");
    assert property (p_restore_requires_save) else $error("LP: 未完成 save 就 restore");
endmodule
```

### 4. Level Shifter验证

> Level Shifter 属结构检查（UPF 静态检查）范畴，电压切换行为应由 UPF 感知仿真验证。

- [ ] 所有跨电压域信号都插入了 level shifter
- [ ] 方向正确（低压→高压与高压→低压使用不同单元）
- [ ] always-on 信号不经过可关断域
- [ ] 电压切换过程中无 X 传播到功能逻辑

### 5. 时钟门控验证

```systemverilog
module clock_gating_checker (
    input logic clk,
    input logic rst_n,
    input logic gate_enable,
    input logic gated_clk
);
    int unsigned edges;
    always @(posedge gated_clk) edges <= edges + 1;

    // 门控使能后，gated_clk 不应再出现上升沿
    property p_no_edge_when_gated;
        @(posedge clk) disable iff (!rst_n)
        gate_enable |=> (edges == $past(edges));
    endproperty

    // 门控撤销后应在 5 拍内恢复翻转
    property p_resume_after_ungate;
        @(posedge clk) disable iff (!rst_n)
        $fell(gate_enable) |-> ##[1:5] (edges != $past(edges));
    endproperty

    assert property (p_no_edge_when_gated)  else $error("LP: 门控使能后时钟仍在翻转");
    assert property (p_resume_after_ungate) else $error("LP: 撤销门控后时钟未恢复");
endmodule
```

> 补充：门控期间内部节点不应翻转，此类检查需靠 toggle coverage 与功耗仿真（如 PrimePower）交叉确认，RTL SVA 无法直接判断"节点不翻转"。

### 6. Wake-up验证

```systemverilog
module wakeup_checker #(
    parameter int MIN_CYCLES = 10,
    parameter int MAX_CYCLES = 1000
) (
    input logic clk,
    input logic rst_n,
    input logic wake_req,
    input logic active
);
    // 唤醒请求后必须在 [MIN, MAX] 拍内回到 ACTIVE
    property p_wakeup_latency;
        @(posedge clk) disable iff (!rst_n)
        $rose(wake_req) |-> ##[MIN_CYCLES:MAX_CYCLES] active;
    endproperty

    assert property (p_wakeup_latency) else $error("LP: 唤醒延迟超出规格");
endmodule
```

### 7. Wake-up毛刺检查

- [ ] 唤醒过程中控制信号无毛刺（assertion + 波形交叉确认）
- [ ] 唤醒路径上的跨域信号满足 CDC 要求（配合 CDC 检查清单）

## 低功耗测试用例

### 1. 基本功耗状态切换

```verilog
class low_power_basic_seq extends uvm_sequence;
    task body();
        // Active -> Idle
        test_active_to_idle();
        
        // Idle -> Active
        test_idle_to_active();
        
        // Idle -> Retention
        test_idle_to_retention();
        
        // Retention -> Active
        test_retention_to_active();
    endtask
endclass
```

### 2. 完整电源关断序列

```verilog
class power_down_seq extends uvm_sequence;
    task body();
        // 1. 确保没有挂起的操作
        wait_idle();
        
        // 2. 保存Retention数据
        send_save_command();
        wait(save_done);
        
        // 3. 隔离输出
        enable_output_isolation();
        
        // 4. 关断时钟
        disable_clock();
        
        // 5. 关断电源
        power_down_domain();
        
        // 6. 验证电源已关断
        verify_domain_powered_off();
    endtask
endclass

class power_up_seq extends uvm_sequence;
    task body();
        // 1. 开启电源
        power_up_domain();
        
        // 2. 等待电源稳定
        wait_power_stable();
        
        // 3. 恢复时钟
        enable_clock();
        
        // 4. 禁用Isolation
        disable_output_isolation();
        
        // 5. 恢复Retention数据
        send_restore_command();
        wait(restore_done);
        
        // 6. 验证恢复完成
        verify_domain_functional();
    endtask
endclass
```

### 3. DVFS验证

```verilog
class dvfs_sequence extends uvm_sequence;
    // 电压/频率对
    bit [15:0] voltage_levels[] = '{ 800, 700, 600, 500 };  // mV
    bit [15:0] freq_levels[]   = '{2000, 1800, 1200, 800}; // MHz
    
    task body();
        // 从高频高压开始
        for (int i = 0; i < voltage_levels.size(); i++) begin
            // 设置电压
            set_voltage(voltage_levels[i]);
            
            // 等待电压稳定
            wait_voltage_stable();
            
            // 设置频率
            set_frequency(freq_levels[i]);
            
            // 验证功能正常
            verify_operation();
        end
    endtask
endclass
```

## 低功耗验证Checklist

### 架构设计
- [ ] 电源域划分合理
- [ ] Always-on域包含关键逻辑
- [ ] Isolation cell数量和位置正确
- [ ] Retention寄存器规划

### 功耗状态机
- [ ] 所有状态转换路径覆盖
- [ ] 禁止的转换被正确阻止
- [ ] 状态转换时间符合规范
- [ ] 状态编码正确

### Isolation
- [ ] 所有跨域信号有Isolation
- [ ] Isolation值正确（0/1/保持）
- [ ] Isolation timing正确

### Retention
- [ ] SAVE/RESTORE序列正确
- [ ] Retention数据完整性
- [ ] 恢复后的状态正确

### Level Shifter
- [ ] 跨电压域信号有Level Shifter
- [ ] 方向正确（双向/单向）
- [ ] 延迟在范围内

### 时钟门控
- [ ] 功能正确性
- [ ] 无毛刺
- [ ] 功耗节省效果

### Wake-up
- [ ] Wake-up时间符合规范
- [ ] Wake-up后状态恢复
- [ ] 无数据丢失
- [ ] 无毛刺/异常

### DVFS
- [ ] 电压/频率匹配
- [ ] 电压稳定后再调频
- [ ] 频率变化时序正确
- [ ] 功能在所有PVT下正常

## 工具与技术

### 静态检查
- UPF/CPF语法检查
- 功耗意图完整性检查
- Isolation连接性检查
- Retention寄存器检查

### 动态验证
- 功耗状态机覆盖
- 时序仿真
- 低功耗UPF感知仿真
- 功耗计算

### 形式验证
- 状态机等价性
- Isolation完整性
- Retention正确性

## 总结

低功耗验证核心要点：

1. **理解架构** - 电压域、功率门控、Isolation设计
2. **验证意图** - UPF/CPF描述的功耗意图是否正确实现
3. **覆盖完整** - 所有功耗状态和转换路径
4. **时序正确** - 状态切换序列、保持时间
5. **数据完整** - Retention数据不丢失
6. **功能正确** - Wake-up后系统正常工作
