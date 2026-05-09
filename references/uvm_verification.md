# UVM实战指南（UVM Primer Study Notes）

## 概述

本文档从《UVM实战（卷Ⅰ）》（张强著）提取关键内容，涵盖UVM核心概念、验证平台组件、进阶机制等。

## UVM是什么

UVM（Universal Verification Methodology）是一个基于SystemVerilog的验证方法学，由Accellera在2011年正式推出，得到Synopsys、Mentor、Cadence三大EDA厂商支持。

**UVM的核心价值：**
- 提供标准化的验证平台组件
- 支持可重用、可配置的验证环境
- 内置factory、phase、sequence等核心机制
- 集成寄存器模型（RAL）

## UVM发展史

```
OVM (2008) ────────────────────────────────────→ UVM (2011)
    │                                                ↑
    │                                                │
    └── VMM (2006, Synopsys) ──────────────────────┘
         (后期开源，吸收OVM优点)
```

**为什么选择UVM：**
1. EDA厂商全面支持
2. 开源、免费
3. 继承OVM/VMM优点
4. 社区活跃、资源丰富

## UVM验证平台基础

### 平台组成

```
UVM验证平台
├── DUT (Design Under Test)
├── Driver     - 驱动激励
├── Monitor    - 采集输出
├── Sequencer  - 发送激励序列
├── Agent      - 封装driver/sequencer/monitor
├── Reference Model - 参考模型
├── Scoreboard - 比对结果
└── Environment - 顶层封装
```

### 最简单的验证平台

```verilog
// UVM验证平台的最简单实现
class my_driver extends uvm_driver #(my_transaction);
    `uvm_component_utils(my_driver)
    
    virtual dut_if vif;  // virtual interface
    
    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction
    
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        // 获取virtual interface
        if (!uvm_config_db #(virtual dut_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set")
    endfunction
    
    task run_phase(uvm_phase phase);
        forever begin
            seq_item_port.get_next_item(req);
            drive_transaction(req);
            seq_item_port.item_done();
        end
    endtask
    
    virtual protected task drive_transaction(my_transaction tr);
        // 驱动逻辑
    endtask
endclass
```

## UVM核心机制

### 1. factory机制

Factory允许在运行时通过字符串创建对象并重载类。

```verilog
// factory注册
class my_driver extends uvm_driver;
    `uvm_component_utils(my_driver)  // factory注册宏
    
    // 构造函数
    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction
endclass

// 运行时创建（代替new）
my_driver drv = my_driver::type_id::create("drv", this);

// 重载示例
class my_driver_ext extends my_driver;
    `uvm_component_utils(my_driver_ext)
    // 重载driver的行为
endclass

// 在test中重载
class base_test extends uvm_test;
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        // 将my_driver替换为my_driver_ext
        uvm_factory::get()->set_type_override_by_type(
            my_driver::get_type(), 
            my_driver_ext::get_type()
        );
    endfunction
endclass
```

**factory优势：**
- 可以在不修改原有类的情况下替换实现
- 支持按类型或按名称重载
- 是UVM可重用的基础

### 2. objection机制

控制仿真的开始和结束。

```verilog
task run_phase(uvm_phase phase);
    // 升起objection
    phase.raise_objection(this);
    
    // 执行测试内容
    #1000;
    
    // 放下objection，结束仿真
    phase.drop_objection(this);
endtask

// 带drain_time的objection
phase.set_drain_time(this, 100ns);  // drop后等待100ns再结束
```

### 3. virtual interface

连接DUT与验证平台。

```verilog
// 在interface中定义信号
interface dut_if;
    logic clk;
    logic rst_n;
    logic [31:0] data;
endinterface

// 在test中设置virtual interface
class my_test extends uvm_test;
    virtual dut_if vif;
    
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        // 通过config_db设置vif
        uvm_config_db #(virtual dut_if)::set(this, "env.agent.drv", "vif", vif);
    endfunction
endclass
```

### 4. phase机制

UVM的phase按顺序执行：

```
build_phase      → function phase (构建)
connect_phase    → function phase (连接)
end_of_elaboration_phase → function phase
start_of_simulation_phase → function phase
run_phase        → task phase (运行) ← 主要工作在这里
extract_phase    → function phase (提取结果)
check_phase      → function phase (检查)
report_phase     → function phase (报告)
```

**task phase vs function phase：**
- function phase：不耗时，立即执行
- task phase：可以消耗时间（如run_phase）

```verilog
function void build_phase(uvm_phase phase);
    // 创建组件、设置配置
endfunction

task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    // 启动sequence等
    phase.drop_objection(this);
endtask
```

### 5. sequence机制

Sequence是UVM的核心特性，用于生成激励。

```verilog
// 定义transaction
class my_transaction extends uvm_sequence_item;
    rand bit [31:0] addr;
    rand bit [31:0] data;
    `uvm_object_utils_begin(my_transaction)
    `uvm_field_int(addr, UVM_ALL_ON)
    `uvm_field_int(data, UVM_ALL_ON)
    `uvm_object_utils_end
endclass

// 定义sequence
class my_sequence extends uvm_sequence #(my_transaction);
    `uvm_object_utils(my_sequence)
    
    task body();
        for (int i = 0; i < 10; i++) begin
            `uvm_create(req)           // 创建transaction
            assert(req.randomize());   // 随机化
            `uvm_send(req);            // 发送
        end
    endtask
endclass

// 在test中启动sequence
class my_test extends uvm_test;
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        // 设置default_sequence
        uvm_config_db #(uvm_object_wrapper)::set(
            this, "env.agnt.seqr.main_phase", 
            "default_sequence", 
            my_sequence::get_type()
        );
    endfunction
endclass
```

**sequence仲裁：**
```verilog
// lock操作 - 独占sequencer
seq.lock();
// ... 执行关键操作
seq.unlock();

// grab操作 - 优先级更高的独占
seq.grab();
// ... 执行关键操作
seq.ungrab();
```

### 6. config_db机制

跨层次传递配置参数。

```verilog
// set (在某处设置)
uvm_config_db #(int)::set(this, "env.agent.driver", "verbosity", 100);

// get (在组件中获取)
int verbosity;
if (!uvm_config_db #(int)::get(this, "my_path", "verbosity", verbosity))
    `uvm_warning("NOCFG", "verbosity not set");

// 通配符支持
uvm_config_db #(virtual dut_if)::set(this, "*", "vif", vif);

// 跨层次设置
uvm_config_db #(int)::set(this, "env*.driver", "depth", 16);
```

### 7. TLM通信

TLM（Transaction Level Modeling）用于组件间通信。

```verilog
// 定义analysis端口（发往多个IMP）
uvm_analysis_port #(my_transaction) ap;

// 定义blocking_get端口
uvm_blocking_get_port #(my_transaction) get_port;

// FIFO连接
uvm_tlm_fifo #(my_transaction) fifo;

// analysis端口连接monitor到scoreboard
monitor.ap.connect(scoreboard.analysis_export);

// get端口连接
driver.get_port.connect(fifo.get_export);
```

### 8. 寄存器模型

RAL（Register Abstraction Layer）简化寄存器验证。

```verilog
// 定义寄存器
class reg_model extends uvm_reg_block;
    rand uvm_reg cpu_ctrl;
    rand uvm_reg status_reg;
    
    virtual function void build();
        cpu_ctrl = uvm_reg::type_id::create("cpu_ctrl");
        cpu_ctrl.configure(this, null, "");
        cpu_ctrl.build();
        
        default_map.add_reg(cpu_ctrl, 'h00);
    endfunction
endclass

// 使用寄存器模型前门访问
my_reg_model.cpu_ctrl.read(status, value, UVM_FRONTDOOR);

// 使用寄存器模型后门访问
my_reg_model.cpu_ctrl.read(status, value, UVM_BACKDOOR);

// 寄存器prediction
uvm_reg_predictor #(ahb_transaction) predictor = new();
predictor.map = reg_model.default_map;
predictor.adapter = adapter;
agent.mon.ap.connect(predictor.bus_in);
```

### 9. callback机制

在不修改类的情况下扩展功能。

```verilog
// 定义callback类
class my_callback extends uvm_callback;
    `uvm_object_utils(my_callback)
    
    virtual task pre_driver(my_driver driver);
        `uvm_info("CB", "pre_driver called", UVM_MEDIUM)
    endtask
    
    virtual task post_driver(my_driver driver);
        `uvm_info("CB", "post_driver called", UVM_MEDIUM)
    endtask
endclass

// 在test中添加callback
class my_test extends uvm_test;
    my_callback cb;
    
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        cb = my_callback::type_id::create("cb");
        uvm_callbacks #(my_driver, my_callback)::add(env.agent.driver, cb);
    endfunction
endclass

// 在driver中使用callback
task run_phase(uvm_phase phase);
    forever begin
        seq_item_port.get_next_item(req);
        pre_do(req);           // callback
        drive_transaction(req);
        mid_do(req);            // callback
        seq_item_port.item_done();
        post_do(req);          // callback
    end
endtask
```

## UVM进阶主题

### virtual sequence

协调多个sequencer。

```verilog
class virtual_sequence extends uvm_sequence #(uvm_sequence_item);
    `uvm_object_utils(virtual_sequence)
    
    my_sequence_1 seq1;
    my_sequence_2 seq2;
    
    virtual task body();
        fork
            seq1.start(env.sequencer1);
            seq2.start(env.sequencer2);
        join
    endtask
endclass
```

### 层次化验证平台

```
test
└── env
    ├── agent1 (driver/monitor/sequencer)
    ├── agent2 (driver/monitor/sequencer)
    ├── reference_model
    └── scoreboard
```

## UVM验证Checklist

### 基础组件
- [ ] transaction定义完整（随机约束）
- [ ] driver正确实现drive_transaction
- [ ] monitor正确采集数据
- [ ] sequencer正确处理sequence

### 核心机制
- [ ] factory机制正常工作
- [ ] objection正确升起/放下
- [ ] virtual interface正确连接
- [ ] config_db正确配置

### 高级特性
- [ ] sequence随机化正确
- [ ] TLM端口连接正确
- [ ] 寄存器模型集成
- [ ] callback按预期执行

## 参考资料

- 《UVM实战（卷Ⅰ）》- 张强
- UVM 1.2 Class Reference Manual
- UVM User Guide 1.2
- 《The UVM Primer》
- Verdi UVM Debug User Guide