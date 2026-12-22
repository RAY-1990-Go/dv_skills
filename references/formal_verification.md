# 形式验证流程

> 适用范围：RTL 属性检查（ABV）、RTL 与网表等价性检查、CDC 结构检查
> 约定：属性用 SVA 描述，同一份属性既用于仿真也用于形式工具；工具命令以 VC Formal / JasperGold / Formality 为例，具体选项以所用版本手册为准

## 目录

1. [适用边界与选型](#1-适用边界与选型)
2. [属性分类](#2-属性分类)
3. [属性与约束的写法](#3-属性与约束的写法)
4. [工具与流程](#4-工具与流程)
5. [收敛策略](#5-收敛策略)
6. [反例分析](#6-反例分析)
7. [等价性检查](#7-等价性检查)
8. [形式化 CDC 结构检查](#8-形式化-cdc-结构检查)
9. [常见错误写法](#9-常见错误写法)
10. [检查清单](#10-检查清单)

---

## 1. 适用边界与选型

### 1.1 形式方法能做什么

| 方法 | 回答的问题 | 典型对象 |
|------|-----------|---------|
| 属性检查（model checking） | 设计在所有合法输入下是否始终满足某性质 | 仲裁、状态机、握手、FIFO、互斥、死锁 |
| 等价性检查（LEC） | RTL 与综合后网表功能是否一致 | 综合/插扫描/时钟树改动后 |
| 结构/协议检查 | CDC 同步结构、复位结构是否合规 | 跨时钟域、复位域 |

### 1.2 什么时候不该用

- 数据通路为主的设计（大位宽乘法、CRC 全流程、加解密）：状态空间爆炸，收益低
- 超大存储器阵列：需要大量抽象，容易把问题也抽象掉
- 依赖软件行为的场景：只能靠仿真或软硬协同

### 1.3 选型建议

- 控制逻辑、协议状态机：**优先形式**，比随机仿真更容易穷尽边界
- 数据通路：仿真为主，形式只证局部不变式（如"输出恒等于输入的某函数"）
- 综合后：必做等价性检查，替代"再跑一遍全量回归"的土办法
- CDC：先结构检查（lint/CDC 工具），再用形式证握手协议

---

## 2. 属性分类

| 类型 | 含义 | SVA 形式 | 例 |
|------|------|---------|-----|
| 安全性（safety） | 永远不发生坏事 | `assert property`，前件用 `\|->` / `\|=>` | 两级 grant 不同时为 1 |
| 活性（liveness） | 好事最终会发生 | 带 `##[1:N]` 或 `s_eventually` | 请求最终被响应 |
| 不变式（invariant） | 任何可达状态都成立 | 无前件的 `assert property` | FIFO 占用不超深度 |
| 覆盖/可达性 | 某场景是否可达 | `cover property` | 错误分支可达 |
| 约束（assume） | 环境只产生合法输入 | `assume property` | 同一时刻最多一个请求者 |

> 安全性属性容易证、活性属性容易超时。工程上先把安全性证完，再用有界活性（`##[1:N]`）替代无界活性，最后才尝试无界证明。

---

## 3. 属性与约束的写法

### 3.1 三条基本原则

1. **约束与检查分离**：`assume` 只描述环境，`assert` 只描述设计义务
2. **时钟与复位显式**：每条属性都写 `@(posedge clk) disable iff (!rst_n)`
3. **禁止同义反复**：`req |-> req`、`ack |-> ack` 这类属性证明很快但毫无价值

### 3.2 常用属性模板

```systemverilog
// 1) 安全性：grant 不能同时给两个请求者
property p_grant_onehot;
    @(posedge clk) disable iff (!rst_n)
    $onehot0(grant);
endproperty

assert property (p_grant_onehot)
else `uvm_error("FM", "grant 出现多位同时有效")

// 2) 活性（有界）：请求必须在 16 拍内被响应
property p_req_eventually_ack;
    @(posedge clk) disable iff (!rst_n)
    req |-> ##[1:16] ack;
endproperty

assert property (p_req_eventually_ack)
else `uvm_error("FM", "请求在 16 拍内未被响应")

// 3) 不变式：FIFO 占用不超过深度
property p_fifo_capacity;
    @(posedge clk) disable iff (!rst_n)
    used <= DEPTH;
endproperty

assert property (p_fifo_capacity)
else `uvm_error("FM", $sformatf("FIFO 占用越界: used=%0d", used))

// 4) 环境约束：同一时刻最多一个请求者
property p_env_req_onehot;
    @(posedge clk) disable iff (!rst_n)
    $onehot0(req);
endproperty

assume property (p_env_req_onehot)
```

### 3.3 约束写错的两种后果

| 约束 | 后果 | 表现 |
|------|------|------|
| 过强（把真实场景排除） | **假通过**：设计在真实输入下会错，但形式证明成功 | 属性 PROVEN，仿真却挂 |
| 过弱（允许非法输入） | **假失败**：反例来自不可能出现的输入 | 大量反例都是同一个非法组合 |

自检方法：把每个 `assume` 单独转成 `cover property`，确认它确实能被满足且不排除关键场景。

---

## 4. 工具与流程

### 4.1 属性检查流程

```text
读入 RTL → elaborate 顶层 → 指定时钟/复位 → 加载 assume → 证明 assert → 分析结果
```

VC Formal 示例：

```bash
vc_formal -f filelist.f -top soc_top -mode assert -timeout 3600
```

JasperGold 示例（Tcl 批处理）：

```tcl
analyze -sv09 -f filelist.f
elaborate -top soc_top -bbox_m sram_model
clock clk
reset -none
prove -all
report -summary
```

要点：

- `clock` 必须显式指定，抽象出来的门控时钟要能被识别
- `reset -none` 表示复位由属性中的 `disable iff` 处理；若用工具复位，需与 RTL 一致
- 大存储器用 `-bbox_m` 黑盒，但要在属性里补上对外行为的约束

### 4.2 结果分类

| 结果 | 含义 | 处理 |
|------|------|------|
| PROVEN | 全状态空间成立 | 记录到证明清单 |
| FAILED | 找到反例 | 分析是设计错、约束错还是属性错 |
| BOUNDED | 在 N 拍内成立 | 说明边界依据，必要时加大 N |
| UNKNOWN | 超时/状态爆炸 | 简化模型或增加辅助属性后重跑 |
| UNREACHABLE | 前件不可达 | 检查约束是否过强 |

**UNKNOWN 不能记作通过**，必须显式列出并给处理计划。

---

## 5. 收敛策略

按代价从低到高：

1. **缩小范围**：模块级或子系统级，不要一上来证全芯片
2. **抽象黑盒**：大 RAM、大位宽运算单元、模拟模块黑盒，并补行为约束
3. **切点（cut point）**：把远端逻辑替换为自由输入，先证局部
4. **assume-guarantee**：把子系统 A 已证的性质作为子系统 B 的假设
5. **辅助属性**：先证简单不变式，再拿它当引理证复杂属性
6. **k-induction**：适合不变式类属性，先证基础步再证归纳步
7. **参数缩小**：把 `DEPTH=1024` 降到 8 先证逻辑，再回到真实参数复核

时间预算建议：单条属性设置明确超时（如 1 小时），超时属性单独进"未决清单"，每轮回归重跑，不允许静默丢弃。

---

## 6. 反例分析

拿到反例后先分类，不要直接改 RTL：

| 反例特征 | 判断 | 处理 |
|---------|------|------|
| 输入组合违反接口协议（如同时两个 req 且非 onehot） | 约束不足 | 加强 `assume` |
| 反例中出现未初始化/复位中状态 | 复位约束缺失 | 补 `disable iff` 或复位假设 |
| 输入合法、时序合理、行为确实错 | 设计 bug | 提 bug 单并附波形 |
| 反例依赖不可达状态 | 属性前件过宽 | 加强前件或补不变式 |
| 多条属性同时失败且现象相同 | 同一根因 | 修一处后全量重跑 |

修复后必须**全量重跑**：简化某条属性或加强某条约束，可能让原本证明成功的属性失效。

---

## 7. 等价性检查

用于确认"综合/插扫描/时钟树改动没有改变功能"。

### 7.1 基本流程

```tcl
# Synopsys Formality 示例
read_db lib.db
read_verilog -container r -libname WORK -01 {rtl/top.v rtl/*.v}
read_verilog -container i -libname WORK -01 {netlist/top.v}
set_top r:/WORK/top
set_top i:/WORK/top
match
verify
```

### 7.2 必须处理的差异

| 差异 | 处理 |
|------|------|
| 扫描链插入 | 约束 `scan_en=0`、`scan_mode=0` |
| 时钟门控单元 | 允许工具自动匹配门控（或手工设映射） |
| DFT 专用端口 | 设常量或 don't care |
| 隔离/保留单元 | 黑盒并约束其透明行为 |
| 存储器替换 | 黑盒两侧并保持接口一致 |
| 寄存器复制/重定时 | 允许工具做寄存器匹配，但需确认不是功能变更 |

### 7.3 失败定位

- 先看 unmatched points（未匹配上的寄存器/端口），通常是命名或优化导致，不是功能错
- 再看 failing points，逐个用波形或形式反例定位
- 等价性失败优先怀疑约束（扫描链未屏蔽、门控未映射），其次才是综合脚本

---

## 8. 形式化 CDC 结构检查

形式化 CDC 主要证两件事：**结构合规** 与 **协议正确**。

### 8.1 结构规则

| 场景 | 合规结构 | 形式检查点 |
|------|---------|-----------|
| 单 bit 控制 | 两级（或以上）同步器 | 同步器级数、是否被综合打散 |
| 多 bit 数据 | 格雷码、握手、异步 FIFO | 是否直接多 bit 跨域 |
| 复位跨域 | 复位同步器、异步置位同步释放 | 释放沿是否同步 |
| 脉冲跨域 | 脉冲展宽 + 同步 + 边沿检测 | 脉宽是否足够被采到 |

### 8.2 协议属性

```systemverilog
// 异步 FIFO：写指针不得越过读指针超过深度
property p_afifo_no_overflow;
    @(posedge wclk) disable iff (!wrst_n)
    (wptr_gray_bin - rptr_gray_bin_sync) <= DEPTH;
endproperty

assert property (p_afifo_no_overflow)
else `uvm_error("CDC", "异步 FIFO 写指针越界")

// 握手：请求拉高后必须等到应答才可撤销
property p_hs_req_stable;
    @(posedge src_clk) disable iff (!rst_n)
    (req && !ack) |=> req;
endproperty

assert property (p_hs_req_stable)
else `uvm_error("CDC", "握手请求在应答前被撤销")
```

### 8.3 与 STA 的分工

- 形式 CDC 检查结构与协议，**不做时序分析**
- 亚稳态 MTBF、建立/保持余量由 STA 与工艺库保证（参见 `cdc_verification.md`）
- 两侧结论要合并进 CDC sign-off 报告，缺一不可

---

## 9. 常见错误写法

| 写法 | 问题 | 正确做法 |
|------|------|---------|
| assume 把关键场景排除 | 假通过 | 每个 assume 用 cover 验证可满足性 |
| 属性无时钟/复位约束 | 反例全是复位期噪声 | 每条属性写 `@(posedge clk) disable iff (!rst_n)` |
| 属性同义反复 | 证了等于没证 | 前件与后件必须逻辑独立 |
| 只证安全性，不证活性 | 死锁漏检 | 补有界活性属性 |
| 超时当通过 | 关键属性从未证明 | UNKNOWN 单独列清单并跟踪 |
| 黑盒过多 | 问题被抽象掉 | 黑盒必须补行为约束 |
| 参数与 RTL 不一致 | 证的是另一个设计 | 参数从同一份配置生成 |
| 等价性不屏蔽扫描链 | 大量假失败 | 约束 `scan_en=0` |
| 形式只跑一次 | RTL 改动后失效 | 纳入每夜回归，随 RTL 更新 |

---

## 10. 检查清单

**属性质量**

- [ ] 每条属性都有时钟与复位约束
- [ ] 无同义反复属性
- [ ] 每个 `assume` 都有对应 `cover` 证明可满足
- [ ] 安全性、活性、不变式三类都有覆盖
- [ ] 属性与 SVA 仿真共用同一份源码

**流程**

- [ ] 顶层、时钟、复位、参数从统一配置读取
- [ ] 大存储器/模拟模块黑盒并补行为约束
- [ ] 结果按 PROVEN / FAILED / BOUNDED / UNKNOWN / UNREACHABLE 分类记录
- [ ] UNKNOWN 有超时预算与跟踪计划
- [ ] 每轮 RTL 更新后全量重跑

**等价性**

- [ ] 扫描链、测试端口已约束
- [ ] 时钟门控、隔离/保留单元映射正确
- [ ] unmatched points 已逐条确认非功能差异
- [ ] 报告归档到 sign-off 证据链

**CDC**

- [ ] 结构检查覆盖单 bit、多 bit、复位、脉冲四类跨域
- [ ] 异步 FIFO 指针与握手协议有属性
- [ ] 结论与 STA 的时序结论合并归档
