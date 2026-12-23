# 高速串行接口验证（Ethernet / USB / MIPI / SerDes）

> 适用范围：Ethernet MAC/PCS、USB、MIPI CSI/DSI、SerDes 的子系统级验证
> 约定：高速接口验证依赖 VIP 与 PCS 模型，核心是"协议正确性 + 错误注入 + 性能"

## 目录

1. [高速接口验证挑战](#1-高速接口验证挑战)
2. [Ethernet MAC 与 PCS](#2-ethernet-mac-与-pcs)
3. [USB 验证](#3-usb-验证)
4. [MIPI CSI 与 DSI](#4-mipi-csi-与-dsi)
5. [SerDes 与 PCS](#5-serdes-与-pcs)
6. [高速接口验证策略](#6-高速接口验证策略)
7. [检查清单](#7-检查清单)

---

## 1. 高速接口验证挑战

与低速外设相比，高速串行接口的验证难点：

| 挑战 | 说明 |
|------|------|
| 速率高 | 仿真慢，需要 VIP 的抽象模型（TLM/BFM）替代 bit 级 |
| PCS 编解码 | 8b/10b、64b/66b 编解码的正确性与乱序 |
| 链路训练 | 上电握手、速率协商、lane 对齐 |
| 错误注入 | CRC 错、符号错、链路重传 |
| 性能 | 吞吐、延迟、背压，需长期仿真统计 |

> 高速接口几乎都靠商用 VIP（如 Synopsys / Cadence VIP）做 bit 级协议；自己写 bit 级模型既不划算也不可靠。验证重点放在 VIP 配置、激励序列、scoreboard 与覆盖率。

---

## 2. Ethernet MAC 与 PCS

Ethernet 分 MAC 层（帧处理）与 PCS 层（物理编码）。MAC 验证核心是帧格式与 CRC：

```systemverilog
// Ethernet 帧生成序列
class eth_frame_seq extends uvm_sequence #(eth_item);
    `uvm_object_utils(eth_frame_seq)

    task body();
        eth_item item;
        `uvm_do_with(item, {
            dst_mac     == 48'hFF_FF_FF_FF_FF_FF;  // 广播
            src_mac     == 48'h0011_2233_4455;
            eth_type    == 16'h0800;               // IPv4
            payload_len == 1500;                   // MTU 边界
        })
    endtask
endclass
```

验证要点：

- **帧格式**：前导码、SFD、MAC 头、CRC32
- **MTU 边界**：最小帧（64B）、最大帧（1518B/巨型帧）、超短/超长
- **流控**：pause 帧（802.3x）发送与响应
- **PCS**：8b/10b（千兆）或 64b/66b（万兆）编解码、comma 对齐

```systemverilog
// 帧边界断言：eof 当拍必须 valid
module eth_checker(input logic clk, rst_n, rx_valid, rx_eof);
    property p_eof_valid;
      @(posedge clk) disable iff (!rst_n)
      rx_eof |-> rx_valid;
    endproperty
    assert property (p_eof_valid);
endmodule
```

---

## 3. USB 验证

USB 分四种传输类型，验证重点不同：

| 类型 | 用途 | 验证点 |
|------|------|--------|
| Control | 枚举/配置 | 设备枚举流程、描述符 |
| Bulk | 大块数据 | 吞吐、NAK、重传 |
| Isochronous | 音视频 | 带宽、时序、丢包容忍 |
| Interrupt | 轮询设备 | 轮询间隔、数据上报 |

```systemverilog
// USB 设备枚举序列：GET_DESCRIPTOR → SET_ADDRESS → SET_CONFIGURATION
class usb_enum_seq extends uvm_sequence #(usb_item);
    `uvm_object_utils(usb_enum_seq)

    task body();
        usb_item item;
        `uvm_do_with(item, { setup == GET_DESCRIPTOR; })
        `uvm_do_with(item, { setup == SET_ADDRESS;  addr == 7'h2; })
        `uvm_do_with(item, { setup == SET_CONFIGURATION; cfg == 1; })
    endtask
endclass
```

验证要点：

- **枚举流程**：描述符、地址分配、配置切换
- **包层**：NRZI 编码、bit stuffing、CRC5/CRC16
- **握手**：ACK/NAK/STALL 语义
- **错误注入**：CRC 错、bit stuffing 违例、握手丢失

---

## 4. MIPI CSI 与 DSI

MIPI 分 CSI（摄像头）与 DSI（显示），都是多 lane 差分串行：

| 接口 | 方向 | 数据流 |
|------|------|--------|
| CSI-2 | 传感器 → 处理器 | 图像数据（packet + ECC/CRC） |
| DSI | 处理器 → 显示 | 命令模式 / 视频模式 |

```systemverilog
// CSI-2 图像数据序列：帧起始/结束与行数据
class csi_frame_seq extends uvm_sequence #(csi_item);
    `uvm_object_utils(csi_frame_seq)

    task body();
        csi_item item;
        `uvm_do_with(item, {
            frame_start   == 1;
            vc            == 0;       // 虚拟通道
            data_type     == 0x2A;    // RAW10
            line_len      == 1280;
            frame_len     == 720;
        })
    endtask
endclass
```

验证要点：

- **packet 结构**：包头（DI/WC/ECC）、数据、包尾（CRC）
- **lane 对齐**：多 lane 的起始/结束对齐
- **虚拟通道**：多 VC 的交错与解复用
- **ECC/CRC**：包头 ECC 纠错、包尾 CRC 校验

---

## 5. SerDes 与 PCS

SerDes 完成串行/解串，PCS 做编解码。验证重点是链路训练与对齐：

| 环节 | 验证点 |
|------|--------|
| 编解码 | 8b/10b、64b/66b 编码正确性 |
| 对齐 | comma/alignment marker 对齐 |
| 链路训练 | 上电握手、速率协商、极性反转 |
| 时钟恢复 | CDR 锁定、频偏容忍 |

```systemverilog
// SerDes 对齐检查：收到 alignment marker 后 lane 对齐
module serdes_checker(input logic clk, rst_n, aligned, align_marker);
    property p_aligned_after_marker;
      @(posedge clk) disable iff (!rst_n)
      align_marker |-> ##[1:4] aligned;
    endproperty
    assert property (p_aligned_after_marker);
endmodule
```

> SerDes 的模拟部分（眼图、抖动）不在 RTL 验证范围，RTL 验证用数字 PCS 模型，配合 PRBS 码型做数据完整性。

---

## 6. 高速接口验证策略

| 策略 | 做法 |
|------|------|
| VIP 抽象 | 用 TLM/BFM 级 VIP，避免 bit 级仿真过慢 |
| 错误注入 | CRC 错、符号错、链路重传、乱序 |
| 性能验证 | 吞吐/延迟/背压，长期仿真统计 |
| PRBS | 用 PRBS 码型做数据完整性 |
| 覆盖率 | 帧类型、错误类型、速率、lane 组合 |

```systemverilog
// 性能计数器：统计吞吐与延迟
class perf_monitor extends uvm_component;
    int unsigned byte_cnt;
    real start_time, end_time;

    task run_phase(uvm_phase phase);
        start_time = $realtime;
        // 统计传输字节数与耗时，计算吞吐
    endtask
endclass
```

---

## 7. 检查清单

**协议**

- [ ] 帧/包格式、CRC/ECC 校验覆盖
- [ ] 边界（最小/最大/巨型帧、MTU）覆盖
- [ ] 握手/流控/NAK/STALL 语义覆盖

**错误注入**

- [ ] CRC 错、符号错、bit stuffing 违例注入
- [ ] 链路重传、乱序、握手丢失覆盖
- [ ] 错误后链路恢复可用

**性能与覆盖率**

- [ ] 吞吐、延迟、背压统计达标
- [ ] 帧类型、错误类型、速率、lane 组合覆盖

**断言**

- [ ] 帧边界、对齐、链路训练有断言
- [ ] 每条断言带时钟与 `disable iff (!rst_n)`
