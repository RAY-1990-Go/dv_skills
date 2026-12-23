# 中断与复位验证

> 适用范围：SoC / 子系统中的中断控制与复位逻辑验证，含中断源建模、优先级仲裁、复位释放同步
> 约定：示例以 SystemVerilog + UVM 为主；复位相关断言用 SVA 描述；复位与门级 X 处理的关系见 `references/gls_xprop.md`

## 目录

1. [中断验证的检查维度](#1-中断验证的检查维度)
2. [中断类型与源建模](#2-中断类型与源建模)
3. [中断控制器与优先级仲裁](#3-中断控制器与优先级仲裁)
4. [中断验证场景与竞态](#4-中断验证场景与竞态)
5. [复位类型与复位域](#5-复位类型与复位域)
6. [复位释放与同步](#6-复位释放与同步)
7. [复位期间行为与断言](#7-复位期间行为与断言)
8. [常见错误写法](#8-常见错误写法)
9. [检查清单](#9-检查清单)

---

## 1. 中断验证的检查维度

中断和复位是"数量不多、后果严重"的两类信号，漏测一个 corner 就是整机挂死。核心检查维度：

| 维度 | 关注点 |
|------|--------|
| 触发类型 | 电平触发 / 边沿触发 / 脉冲触发是否按规格识别 |
| 优先级 | 高优先级是否抢占、同级是否按源序号仲裁 |
| 使能与屏蔽 | 全局使能 / 单源使能 / 软件屏蔽的优先级关系 |
| 清除 | 写 1 清 0 / 读清 / 电平源清除后 pending 是否正确 |
| 延迟 | 中断源到 CPU 响应 / 向量跳转的拍数边界 |
| 异常 | 中断丢失、重复中断、清除竞态、共享中断 |

---

## 2. 中断类型与源建模

中断源按触发方式分三类，建模方式不同：

```systemverilog
// 中断源模型：电平 / 边沿 / 脉冲三类触发
class irq_source extends uvm_component;
    typedef enum {LEVEL, EDGE, PULSE} irq_kind_e;
    irq_kind_e kind;
    virtual irq_if vif;

    task run_phase(uvm_phase phase);
        forever begin
            @(posedge vif.clk);
            case (kind)
                LEVEL: vif.irq <= (vif.stim_val) ? 1'b1 : 1'b0; // 电平保持
                EDGE:  if (vif.stim_pulse) vif.irq <= ~vif.irq; // 边沿翻转
                PULSE: vif.irq <= vif.stim_pulse;               // 单拍脉冲
            endcase
        end
    endtask
endclass
```

> 电平型中断必须等源被清除后才释放，否则 CPU 会"清不完又触发"；脉冲型中断要保证宽度足够被控制器采到（至少 1 拍以上，视控制器而定）。

---

## 3. 中断控制器与优先级仲裁

以简化的 PLIC（平台级中断控制器）为例：多源中断 → pending → 优先级仲裁 → 使能过滤 → 送给目标。验证要点是仲裁与使能的关系：

```systemverilog
// 简化中断控制器仲裁模型（reference model）
class plic_refmod extends uvm_component;
    int unsigned prio[64];
    bit en[64];

    function int unsigned pick_highest();
        int unsigned best = 0;
        int unsigned best_prio = 0;
        for (int i = 1; i < 64; i++) begin
            if (en[i] && prio[i] > best_prio) begin
                best = i;
                best_prio = prio[i];
            end
        end
        return best;
    endfunction
endclass
```

仲裁断言（必要条件）：送出的中断源 ID 必须"当前使能且 pending"；"是否为最高优先级"由 reference model 逐拍比对：

```systemverilog
module irq_arb_checker(input logic clk, rst_n, irq_valid, [5:0] irq_id,
                       input logic [63:0] pending, en);
    property p_arbitration;
      @(posedge clk) disable iff (!rst_n)
      irq_valid |-> (pending[irq_id] && en[irq_id]);
    endproperty
    assert property (p_arbitration);
endmodule
```

> 优先级仲裁的 reference model 要和 RTL 用同一份 `prio`/`en` 配置，否则比对的"对"没有意义。测试时重点覆盖：全使能 / 全屏蔽 / 仅最高优先级使能 / 同优先级多源。

---

## 4. 中断验证场景与竞态

| 场景 | 注入方式 | 期望 |
|------|---------|------|
| 中断丢失 | 清除命令与源电平在同一拍变化 | pending 不丢，或按规格丢弃并记录 |
| 重复中断 | 边沿源在清除期间再次翻转 | 不被清掉、可再次触发 |
| 清除竞态 | 写 1 清 0 与新的 pending 同拍 | 新 pending 保留，旧 pending 清除 |
| 优先级抢占 | 低优先级处理中高优先级到来 | 高优先级立即上报 |
| 共享中断 | 多个源共享同一向量 | 软件逐个读源寄存器定位 |

```systemverilog
// 清除竞态：清除与新的 pending 同拍时，pending 不应被误清
property p_clear_no_lost;
  @(posedge clk) disable iff (!rst_n)
  (clear && new_pending) |=> pending;
endproperty
assert property (p_clear_no_lost);
```

---

## 5. 复位类型与复位域

复位分类与验证关注点：

| 类型 | 说明 | 验证关注 |
|------|------|---------|
| 上电复位 | 电源建立后的首次复位 | 所有寄存器进入已知初值 |
| 软复位 | 软件写寄存器触发 | 只复位指定域，配置寄存保持 |
| 局部复位 | 单个模块复位 | 不波及其它模块 |
| 异步复位 | 不经时钟、随时有效 | 释放时需同步，见第 6 节 |
| 同步复位 | 经时钟采样 | 无需释放同步器，但宽度要够 |

复位域（reset domain）是独立于时钟域的概念：不同模块可能由不同复位信号控制，跨复位域的信号同样要做分析（复位域交叉，RDC）。验证时先画出"谁受谁复位"的树状图。

---

## 6. 复位释放与同步

异步复位释放（de-assert）若不加同步，会与时钟沿竞争产生亚稳态。标准做法是两级同步器：

```systemverilog
// 异步复位释放同步器：复位立即生效，释放延后两拍（与时钟同步）
module reset_sync (
    input  logic clk,
    input  logic rst_n_async,   // 异步复位，低有效
    output logic rst_n_sync
);
    logic rst_meta;
    always_ff @(posedge clk or negedge rst_n_async) begin
        if (!rst_n_async) begin
            rst_meta <= 1'b0;
            rst_n_sync <= 1'b0;
        end else begin
            rst_meta <= 1'b1;
            rst_n_sync <= rst_meta;
        end
    end
endmodule
```

释放同步断言：异步复位释放后，同步复位应在两拍内跟随：

```systemverilog
property p_rst_release;
  @(posedge clk)
  $rose(rst_n_async) |-> ##[1:2] rst_n_sync;
endproperty
assert property (p_rst_release);
```

> 复位释放同步器要保证"复位期间输出恒 0、释放后两拍内稳定为 1"。若释放时脉冲宽度不足（小于两拍），同步器可能漏同步——用复位脉冲最小宽度约束来覆盖。

---

## 7. 复位期间行为与断言

复位期间（rst_n=0）RTL 应输出已知值，复位释放后不能有 X 传播到输出：

```systemverilog
module rst_behavior_checker(input logic clk, rst_n, output logic data_out);
    // 复位期间输出必须为 0
    property p_rst_out_zero;
      @(posedge clk) disable iff (!rst_n)
      (!rst_n |-> (data_out == 1'b0));
    endproperty
    assert property (p_rst_out_zero);

    // 复位释放后输出无 X
    property p_no_x_after_rst;
      @(posedge clk) disable iff (!rst_n)
      $rose(rst_n) |-> !$isunknown(data_out);
    endproperty
    assert property (p_no_x_after_rst);
endmodule
```

复位与时钟门控交互：复位必须在时钟门控打开之前生效，否则复位沿可能被门控吞掉。验证时覆盖"复位期间时钟被门控""复位释放与门控使能同拍"两个 corner。

---

## 8. 常见错误写法

| 错误 | 后果 | 正确做法 |
|------|------|---------|
| 异步复位释放不加同步器 | 释放沿亚稳态 | 用两级同步器（第 6 节） |
| 复位期间输出未定 | 下游误动作 / X 传播 | 复位分支显式赋已知值 |
| 电平中断不等到源清除 | 中断风暴 | 源清除后才释放 pending |
| 边沿中断宽度不足 | 控制器采不到 | 保证最小脉冲宽度 |
| 清除竞态未处理 | 中断丢失 | 清除与 pending 同拍做判重 |
| 软复位复位了不该复位的配置 | 配置丢失 | 复位域划分清楚 |

```systemverilog
// 错误示范：异步复位释放无同步，直接给下游
// always_ff @(posedge clk or negedge rst_n) q <= d;  // 若下游直接吃 rst_n 会竞争

// 正确：下游统一用同步后的 rst_n_sync
always_ff @(posedge clk or negedge rst_n_sync) begin
    if (!rst_n_sync) q <= '0;
    else             q <= d;
end
```

---

## 9. 检查清单

**中断**

- [ ] 电平 / 边沿 / 脉冲三类源都有建模与用例
- [ ] 优先级仲裁覆盖全使能 / 全屏蔽 / 同优先级多源
- [ ] 清除竞态（清除与 pending 同拍）有专项用例
- [ ] 丢失 / 重复中断有负向用例
- [ ] 共享中断的源定位流程被覆盖

**复位**

- [ ] 异步复位释放经两级同步器
- [ ] 复位期间所有输出为已知值（无 X 传播）
- [ ] 软复位 / 局部复位不影响保留配置
- [ ] 复位与时钟门控交互有 corner 用例
- [ ] 复位释放最小脉冲宽度有约束

**断言**

- [ ] 仲裁正确性、释放同步、复位后无 X 均有断言
- [ ] 每条断言带时钟与 `disable iff (!rst_n)`
