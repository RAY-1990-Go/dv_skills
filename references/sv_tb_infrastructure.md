# SystemVerilog 验证基础设施

> 适用范围：搭建可复用 testbench 的语言基础，含 interface / clocking block / virtual interface / program / mailbox / semaphore / 数据结构
> 约定：示例遵循 IEEE 1800；这些构造是 UVM 环境的"地基"，先掌握裸 SV 用法再上 UVM 才能理解底层机制

## 目录

1. [interface 与 modport](#1-interface-与-modport)
2. [clocking block 与信号偏斜](#2-clocking-block-与信号偏斜)
3. [virtual interface 的传递](#3-virtual-interface-的传递)
4. [program 块](#4-program-块)
5. [mailbox 与 semaphore](#5-mailbox-与-semaphore)
6. [struct / enum / typedef](#6-struct--enum--typedef)
7. [类型转换](#7-类型转换)
8. [testbench 常用模式](#8-testbench-常用模式)
9. [检查清单](#9-检查清单)

---

## 1. interface 与 modport

interface 把一组信号打包成"总线"，避免在 module 端口列表里成串罗列；modport 规定每个角色的方向，防止误连：

```systemverilog
interface mem_if(input logic clk);
    logic        wr_en;
    logic [31:0] addr;
    logic [31:0] wdata;
    logic [31:0] rdata;

    modport master (output wr_en, addr, wdata, input rdata);
    modport slave  (input wr_en, addr, wdata, output rdata);
endinterface
```

> 验证侧几乎总是通过 modport 的 `tb` 角色接入，避免把 DUT 与激励的方向写反；方向写反是"驱动不了信号 / 读不到信号"的常见根因。

---

## 2. clocking block 与信号偏斜

clocking block 定义"相对时钟沿"的采样与驱动时刻，解决激励/采样与时钟沿的竞争（race）：

```systemverilog
interface bus_if(input logic clk);
    logic req, ack;
    logic [7:0] data;

    clocking cb @(posedge clk);
        default input #1step output #1;
        output req, data;
        input  ack;
    endclocking

    modport tb (clocking cb);
endinterface
```

| 偏斜 | 含义 |
|------|------|
| `input #1step` | 在时钟沿前 1 个时间步采样（取 preponed 值） |
| `input #1` | 在时钟沿后 1ns 采样 |
| `output #1` | 在时钟沿后 1ns 驱动 |

> `#1step` 采样是消除 DUT 与 TB 采样竞争的标准做法；驱动用 `#1`（或 `#0`）保证在时钟沿之后更新，避免覆盖被采样值。

---

## 3. virtual interface 的传递

class 不能直接引用硬件信号，只能通过 virtual interface 间接访问；UVM 里用 config_db 传递：

```systemverilog
class driver extends uvm_driver #(seq_item);
    virtual bus_if vif;

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual bus_if)::get(this, "", "vif", vif))
            `uvm_fatal("DRV", "virtual interface 未配置");
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            @(vif.cb);
            vif.cb.req <= 1'b1;
        end
    endtask
endclass
```

> 在 top 里用 `uvm_config_db #(virtual bus_if)::set(null, "*", "vif", u_bus_if)` 注入。拿到 vif 后优先通过 `vif.cb`（clocking block）访问，而不是直接 `vif.req`。

---

## 4. program 块

program 块用于存放测试主流程，在 reactive region 执行，避免与 DUT 的模块产生调度竞争：

```systemverilog
program automatic test_prog(bus_if vif);
    initial begin
        @(vif.cb);
        vif.cb.req <= 1'b1;
        #100;
        $finish;
    end
endprogram
```

> program 里没有 `always` 块和模块级连线（不能例化其它 module）；所有动作从 `initial` 出发。UVM 环境里 testbench 顶层通常就是一个 program 或 module 里实例化 run_test()。

---

## 5. mailbox 与 semaphore

mailbox 用于组件间传递数据（FIFO 语义），semaphore 用于互斥访问共享资源：

```systemverilog
class producer extends uvm_component;
    mailbox #(int) mbx;

    task run_phase(uvm_phase phase);
        for (int i = 0; i < 10; i++)
            mbx.put(i);
    endtask
endclass

class consumer extends uvm_component;
    mailbox #(int) mbx;
    semaphore sem;

    task run_phase(uvm_phase phase);
        int val;
        sem.get(1);   // 互斥保护
        mbx.get(val); // 取出数据（阻塞直到有数据）
        sem.put(1);
    endtask
endclass
```

| 机制 | 作用 | 阻塞语义 |
|------|------|---------|
| `mailbox.put/get` | 传递数据 | get 在空时阻塞，put 在满（有界）时阻塞 |
| `semaphore.get/put` | 互斥 / 计数 | get 在无钥匙时阻塞 |

> 有界 mailbox（`new(bound)`）可做背压测试；semaphore 常用于保护共享 reference model 或总线模型，避免并发访问破坏状态。

---

## 6. struct / enum / typedef

枚举把状态/命令符号化，结构体打包相关字段，typedef 提升可读性：

```systemverilog
typedef enum logic [1:0] {IDLE, BUSY, DONE} state_e;

typedef struct packed {
    logic [31:0] addr;
    logic [3:0]  id;
    logic        is_write;
} trans_t;

class tb_data;
    state_e state;
    trans_t trans;

    function new();
        state = IDLE;
        trans = '0;
    endfunction
endclass
```

> 用 `packed` 结构体可以直接当位向量整体赋值/比较；枚举值在波形里显示为名字而非数字，调试效率高。默认枚举第一个值是 0，除非显式赋值。

---

## 7. 类型转换

静态转换用 `type'(expr)`，位宽转换与符号转换要注意截断：

```systemverilog
class conv_demo;
    function void demo();
        int a;
        logic [7:0] b;
        a = int'(b);   // 8bit -> 32bit 扩展
        b = 8'(a);     // 32bit -> 8bit 截断
    endfunction
endclass
```

| 写法 | 含义 | 注意 |
|------|------|------|
| `int'(x)` | 静态类型转换 | 高位宽转低位宽会截断 |
| `$cast(y, x)` | 动态转换（类句柄） | 失败返回 0，不报错 |
| `unsigned'(x)` | 符号转换 | 避免有符号比较陷阱 |

> 跨位宽赋值默认是"隐式截断/扩展"，写显式转换能让意图清晰，也便于 lint 检查。

---

## 8. testbench 常用模式

**模式一：单 interface 多 agent** —— 一条总线上挂 master/slave/monitor 三个 agent，通过 modport 区分方向。

**模式二：config 对象集中管理** —— 把分频、帧长、模式等参数放进 config 对象，用 config_db 下发，避免散落的全局变量。

**模式三：factory 覆盖复用** —— 用 `set_type_override` 把基类 sequence/driver 替换成派生类，不改环境代码换场景。

```systemverilog
// 模式三示例：用 factory 覆盖驱动
class slow_driver extends driver;
    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction
endclass

// 在 env 里覆盖
set_type_override_by_type(driver::get_type(), slow_driver::get_type());
```

---

## 9. 检查清单

**基础设施**

- [ ] 信号通过 interface 打包，方向用 modport 约束
- [ ] 驱动/采样通过 clocking block，采样用 `#1step`
- [ ] virtual interface 用 config_db 传递，且在 build_phase 检查是否取到
- [ ] testbench 顶层用 program 或专用 module 启动 run_test()

**数据结构与同步**

- [ ] 状态/命令用 enum，相关字段用 struct 打包
- [ ] 跨组件传数据用 mailbox，互斥访问用 semaphore
- [ ] 类型转换显式写出，避免隐式截断/符号陷阱

**可复用性**

- [ ] 参数集中在 config 对象，经 config_db 下发
- [ ] 换场景优先用 factory override，不改环境代码
