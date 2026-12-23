# 低速外设接口验证（SPI / I2C / UART / GPIO / Timer）

> 适用范围：SoC 低速外设控制器的模块级与子系统级验证，含寄存器、FIFO、中断、DMA 交互
> 约定：示例以 SystemVerilog + UVM 为主；这些接口是 DV 入门和日常最高频的主题，协议虽"慢"但 corner 多

## 目录

1. [外设验证通用方法](#1-外设验证通用方法)
2. [SPI 验证](#2-spi-验证)
3. [I2C 验证](#3-i2c-验证)
4. [UART 验证](#4-uart-验证)
5. [GPIO 验证](#5-gpio-验证)
6. [Timer / PWM / Watchdog 验证](#6-timer--pwm--watchdog-验证)
7. [外设验证检查清单](#7-外设验证检查清单)

---

## 1. 外设验证通用方法

低速外设控制器通常包含：寄存器接口（APB/AHB）、数据 FIFO、协议引擎、中断上报、可选的 DMA 握手。通用验证策略：

| 层次 | 关注点 |
|------|--------|
| 寄存器 | 复位默认值、读写、只读/写 1 清 0、保留位 |
| FIFO | 深度、满空标志、溢出/下溢、阈值中断 |
| 协议 | 时序、主从角色、时钟极性/相位、错误注入 |
| 中断 | 收发完成、FIFO 阈值、错误中断 |
| 边界 | 最大/最小分频、帧长边界、极值波特率 |

> 这些接口的"协议慢"不等于"验证简单"：时钟拉伸、多主仲裁、FIFO 溢出、波特率误差、极性组合等都是高发 bug 点。测试点先按 ST/IT/BT/UT 分层再写用例。

---

## 2. SPI 验证

SPI 核心是 CPOL（时钟空闲电平）与 CPHA（采样相位）组成的 4 种模式，以及主从方向：

| 模式 | CPOL | CPHA | 采样边沿 |
|------|------|------|---------|
| 0 | 0 | 0 | 上升沿采样 |
| 1 | 0 | 1 | 下降沿采样 |
| 2 | 1 | 0 | 下降沿采样 |
| 3 | 1 | 1 | 上升沿采样 |

```systemverilog
// SPI 主设备序列：按模式驱动时钟与数据
class spi_master_seq extends uvm_sequence #(spi_item);
    `uvm_object_utils(spi_master_seq)

    task body();
        spi_item item;
        `uvm_do_with(item, {
            cpol       == 0;
            cpha       == 0;
            data_len   == 8;
            speed_khz  == 1000;
        })
    endtask
endclass
```

验证要点：

- **4 种模式全测**：主从双方模式不一致会读错数据
- **FIFO 深度**：连续写满、读空、阈值中断
- **错误注入**：从设备 NACK（若支持）、总线毛刺、超时
- **多从机**：片选信号互斥、切换时序

---

## 3. I2C 验证

I2C 的高频考点是 **START/STOP 条件、ACK/NACK、时钟拉伸（clock stretching）、多主仲裁**：

```systemverilog
// I2C 总线监控器：采集 START/STOP/ACK/地址
class i2c_monitor extends uvm_monitor;
    virtual i2c_if vif;
    uvm_analysis_port #(i2c_trans) ap;

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            @(negedge vif.sda iff vif.scl); // 检测 START
            // 采集 8 bit 地址 + R/W + ACK
            // ... 采集逻辑 ...
        end
    endtask
endclass
```

验证要点：

- **时钟拉伸**：从设备拉低 SCL 拖慢传输，主设备必须等待
- **多主仲裁**：两个主同时发不同地址，逐位仲裁、败方退让
- **ACK/NACK**：地址无响应、数据无响应
- **重复 START**：读操作先写地址再重复 START 再读

---

## 4. UART 验证

UART 核心是 **波特率、帧格式（起始位/数据位/校验位/停止位）、FIFO 与溢出**：

| 参数 | 典型取值 |
|------|---------|
| 波特率 | 9600 / 115200 / 921600 |
| 数据位 | 5 / 6 / 7 / 8 |
| 校验 | none / even / odd |
| 停止位 | 1 / 1.5 / 2 |

```systemverilog
// UART 帧生成器：按波特率与帧格式逐位驱动
class uart_frame_gen extends uvm_component;
    virtual uart_if vif;
    int baud = 115200;
    int clk_hz = 50_000_000;
    local int bit_cycles = clk_hz / baud;

    task send_byte(bit [7:0] data, bit parity_en, bit even);
        bit par = parity_en ? (even ? ^data : ~^data) : 1'b0;
        vif.tx <= 1'b0;                       // 起始位
        repeat (bit_cycles) @(posedge vif.clk);
        for (int i = 0; i < 8; i++) begin     // 数据位 LSB 先发
            vif.tx <= data[i];
            repeat (bit_cycles) @(posedge vif.clk);
        end
        if (parity_en) begin                  // 校验位
            vif.tx <= par;
            repeat (bit_cycles) @(posedge vif.clk);
        end
        vif.tx <= 1'b1;                       // 停止位
        repeat (bit_cycles) @(posedge vif.clk);
    endtask
endclass
```

验证要点：

- **波特率误差**：时钟分频取整导致的累计误差，长帧末尾是否错位
- **溢出/下溢**：接收 FIFO 满时又来数据（overrun 标志）
- **帧错误**：停止位采样不到 1、校验错
- **背对背帧**：连续发送无空闲间隔

---

## 5. GPIO 验证

GPIO 关注 **方向控制、输出使能、中断（边沿/电平）、上下拉**：

```systemverilog
// GPIO 寄存器模型要点
class gpio_regs extends uvm_reg_block;
    rand uvm_reg dir;   // 方向：1=输出 0=输入
    rand uvm_reg oen;   // 输出使能
    rand uvm_reg data;  // 数据
    rand uvm_reg ie;    // 中断使能
    rand uvm_reg ist;   // 中断状态（写 1 清 0）
endclass
```

验证要点：

- **方向切换**：输入切输出瞬间总线电平不冲突
- **中断边沿**：上升沿 / 下降沿 / 双沿 / 电平触发，去抖
- **上/下拉**：浮空输入时读到确定电平
- **读写语义**：输入脚写无效、输出脚读回实际电平

---

## 6. Timer / PWM / Watchdog 验证

| 模块 | 关键验证点 |
|------|-----------|
| Timer | 计数方向、预分频、比较/溢出、自动重载、捕获 |
| PWM | 周期/占空比、死区、互补输出、更新事件 |
| Watchdog | 超时复位、喂狗窗口、超时后动作 |

```systemverilog
// Timer 溢出中断断言
module timer_checker(input logic clk, rst_n, cnt_full, irq);
    property p_cnt_overflow_irq;
      @(posedge clk) disable iff (!rst_n)
      cnt_full |-> irq;
    endproperty
    assert property (p_cnt_overflow_irq);
endmodule
```

验证要点：

- **预分频边界**：分频值 0 / 1 / 最大值
- **自动重载**：溢出后从重载值继续，而非从 0
- **捕获**：捕获到当前计数值的时序
- **Watchdog 喂狗窗口**：窗口前喂狗报错、窗口内喂狗清零、超时复位
- **PWM 死区**：互补输出不重叠，死区时间精确

---

## 7. 外设验证检查清单

**通用**

- [ ] 寄存器复位默认值与读写语义全覆盖
- [ ] FIFO 满/空/阈值中断/溢出下溢有专项用例
- [ ] 收发完成中断、错误中断上报正确
- [ ] 边界值：最小/最大分频、帧长极值、极值波特率

**SPI / I2C / UART**

- [ ] SPI 4 种模式（CPOL/CPHA）全测
- [ ] I2C 时钟拉伸、多主仲裁、重复 START 有用例
- [ ] UART 波特率误差、overrun、帧错误/校验错有负向用例

**GPIO / Timer / PWM / Watchdog**

- [ ] GPIO 方向切换、中断边沿、上下拉覆盖
- [ ] Timer 预分频/自动重载/捕获边界覆盖
- [ ] PWM 死区与占空比精度覆盖
- [ ] Watchdog 喂狗窗口与超时复位覆盖
