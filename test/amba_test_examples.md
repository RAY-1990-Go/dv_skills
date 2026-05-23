# AMBA协议测试示例（AMBA Protocol Test Examples）

## 概述

本文档提供AMBA总线协议（AXI/AHB/APB）的验证测试示例，涵盖常见协议测试点和边界场景。

## 1. AXI4协议测试

### 1.1 AXI4突发传输测试

```verilog
// AXI4突发类型：FIXED, INCR, WRAP
// 突发长度：1-256（AXI3），1-256（AXI4）
// 突发宽度：1, 2, 4, 8, 16, 32, 64, 128 bytes

class axi_burst_type_test extends uvm_sequence;
    `uvm_object_utils(axi_burst_type_test)

    typedef enum {FIXED, INCR, WRAP} burst_type_t;
    typedef enum {1BYTE, 2BYTE, 4BYTE, 8BYTE, 16BYTE, 32BYTE, 64BYTE, 128BYTE} burst_size_t;

    // 突发类型测试用例
    burst_type_t burst_types[] = '{FIXED, INCR, WRAP};
    bit [7:0] burst_lengths[] = '{1, 2, 4, 8, 16, 32, 64, 128, 256};

    task body();
        foreach (burst_types[i]) begin
            foreach (burst_lengths[j]) begin
                `uvm_do_with(wr_seq, {
                    wr_seq.awburst == burst_types[i];
                    wr_seq.awlen   == burst_lengths[j] - 1;
                    wr_seq.awsize  == 3'b010;  // 4 bytes
                })
                `uvm_do_with(rd_seq, {
                    rd_seq.arburst == burst_types[i];
                    rd_seq.arlen   == burst_lengths[j] - 1;
                    rd_seq.arsize  == 3'b010;
                })
            end
        end
    endtask
endclass
```

### 1.2 AXI4Outstanding传输测试

```verilog
// AXI4 Outstanding特性：支持多个in-flight事务
// AWREADY/AWVALID handshake后可不等待B response继续发下一个AW

class axi_outstanding_test extends uvm_sequence;
    `uvm_object_utils(axi_outstanding_test)

    // 测试不同Outstanding深度
    int outstanding_depths[] = '{1, 2, 4, 8, 16};

    task body();
        foreach (outstanding_depths[i]) begin
            test_outstanding_level(outstanding_depths[i]);
        end
    endtask

    task test_outstanding_level(int depth);
        fork
            begin
                // 连续发送多个写地址
                for (int j = 0; j < depth; j++) begin
                    `uvm_do_with(wr_addr_seq, {
                        wr_addr_seq.awaddr == (j * 'h100);
                        wr_addr_seq.awid   == j;
                    })
                end
            end
            begin
                // 同时发送写数据
                for (int j = 0; j < depth; j++) begin
                    `uvm_do_with(wr_data_seq, {
                        wr_data_seq.wdata  == (j * 'h100);
                        wr_data_seq.wstrb  == 'hF;
                        wr_data_seq.wlast  == (j == depth-1);
                    })
                end
            end
            begin
                // 接收响应
                for (int j = 0; j < depth; j++) begin
                    `uvm_do_with(b_resp_seq, {
                        b_resp_seq.bid   == j;
                    })
                end
            end
        join
    endtask
endclass
```

### 1.3 AXI4原子操作测试

```verilog
// AXI4原子操作：Atomic transactons
// ATOMIC11, ATOMIC10, ATOMIC01, ATOMIC00

class axi_atomic_test extends uvm_sequence;
    `uvm_object_utils(axi_atomic_test)

    typedef enum {
        ATOMIC11,  // Exclusive access
        ATOMIC10,  // Atomic load
        ATOMIC01,  // Atomic store
        ATOMIC00   // Atomic swap
    } atomic_op_t;

    atomic_op_t atomic_ops[] = '{ATOMIC11, ATOMIC10, ATOMIC01, ATOMIC00};

    task body();
        foreach (atomic_ops[i]) begin
            `uvm_do_with(atomic_seq, {
                atomic_seq.atomic_op == atomic_ops[i];
            })
        end
    endtask
endclass
```

## 2. AHB协议测试

### 2.1 AHB突发传输测试

```verilog
// AHB突发类型：SINGLE, INCR, WRAP
// 突发长度：1-16 beats

class ahb_burst_test extends uvm_sequence;
    `uvm_object_utils(ahb_burst_test)

    typedef enum {SINGLE, INCR, WRAP4, WRAP8, WRAP16} burst_t;
    typedef enum {BYTE, HALFWORD, WORD, DWORD} size_t;

    burst_t bursts[] = '{SINGLE, INCR, WRAP4, WRAP8, WRAP16};
    int lengths[]     = '{1, 2, 4, 8, 16};

    task body();
        foreach (bursts[i]) begin
            foreach (lengths[j]) begin
                `uvm_do_with(ahb_seq, {
                    ahb_seq.burst  == bursts[i];
                    ahb_seq.length == lengths[j];
                    ahb_seq.size   == WORD;
                })
            end
        end
    endtask
endclass
```

### 2.2 AHB Master/Slave握手测试

```verilog
// AHB handshake: HREADY, HTRANS, HREADYOUT
// HTRANS: NONSEQ, SEQ, IDLE, BUSY

class ahb_handshake_test extends uvm_sequence;
    `uvm_object_utils(ahb_handshake_test)

    task body();
        // 测试IDLE插入
        test_idle_insertion();

        // 测试BUSY插入
        test_busy_insertion();

        // 测试等待周期
        test_hready_wait();

        // 测试连续传输
        test_consecutive_transfer();
    endtask

    task test_idle_insertion();
        `uvm_do_with(ahb_seq, {
            ahb_seq.htrans == IDLE;
            ahb_seq.hready == 1;
        })
        `uvm_do_with(ahb_seq, {
            ahb_seq.htrans == NONSEQ;
            ahb_seq.haddr  == 'h100;
        })
    endtask

    task test_busy_insertion();
        `uvm_do_with(ahb_seq, {
            ahb_seq.htrans == NONSEQ;
        })
        `uvm_do_with(ahb_seq, {
            ahb_seq.htrans == BUSY;
        })
        `uvm_do_with(ahb_seq, {
            ahb_seq.htrans == SEQ;
        })
    endtask

    task test_hready_wait();
        `uvm_do_with(ahb_seq, {
            ahb_seq.hready    == 0;  // Wait state
            ahb_seq.hreadyout == 1;
        })
    endtask
endclass
```

## 3. APB协议测试

### 3.1 APB基本传输测试

```verilog
// APB协议：PSEL, PENABLE, PWRITE, PRDATA, PWDATA
// APB3: PREADY, PSLVERR added

class apb_basic_test extends uvm_sequence;
    `uvm_object_utils(apb_basic_test)

    task body();
        // 读操作
        test_read();

        // 写操作
        test_write();

        // 错误响应
        test_error_response();
    endtask

    task test_read();
        `uvm_do_with(apb_seq, {
            apb_seq.paddr   == 'h0000;
            apb_seq.pwrite  == 0;
            apb_seq.psel    == 1;
            apb_seq.penable == 1;
        })
    endtask

    task test_write();
        `uvm_do_with(apb_seq, {
            apb_seq.paddr   == 'h0004;
            apb_seq.pwrite  == 1;
            apb_seq.pwdata  == 'hDEADBEEF;
            apb_seq.psel    == 1;
            apb_seq.penable == 1;
        })
    endtask

    task test_error_response();
        `uvm_do_with(apb_seq, {
            apb_seq.paddr     == 'hFFFF;
            apb_seq.pslverr    == 1;
        })
    endtask
endclass
```

### 3.2 APB地址边界测试

```verilog
class apb_addr_boundary_test extends uvm_sequence;
    `uvm_object_utils(apb_addr_boundary_test)

    bit [31:0] addr_boundaries[] = '{
        'h0000_0000,  // 起始地址
        'h0000_0001,  // 第一个有效地址
        'h0000_0FFF,  // 4KB边界
        'h0001_0000,  // 64KB边界
        'hFFFF_FFFC,  // 接近最大地址
        'hFFFF_FFFF   // 最大地址
    };

    task body();
        foreach (addr_boundaries[i]) begin
            `uvm_do_with(apb_seq, {
                apb_seq.paddr == addr_boundaries[i];
            })
        end
    endtask
endclass
```

## 4. AXI下AMBA一致性测试

### 4.1 一致性边界测试

```verilog
// 测试不同协议之间的边界交互
class amba_consistency_test extends uvm_sequence;
    `uvm_object_utils(amba_consistency_test)

    task body();
        // AXI-AHB桥接测试
        test_axi_ahb_bridge();

        // AHB-APB桥接测试
        test_ahb_apb_bridge();
    endtask

    task test_axi_ahb_bridge();
        // AXI突发 -> AHB突发转换
        `uvm_do_with(wr_seq, {
            wr_seq.awlen   == 7;  // INCR8
            wr_seq.awsize == 3'b010;  // 4 bytes
        })
        #10;
        check_ahb_burst(8);
    endtask

    task test_ahb_apb_bridge();
        // AHB突发 -> APB单次转换
        `uvm_do_with(ahb_seq, {
            ahb_seq.burst == INCR;
            ahb_seq.length == 4;
        })
        #10;
        check_apb_transfers(4);
    endtask
endclass
```

## 5. AMBA协议Checklist

### AXI4协议测试点
- [ ] 突发类型：FIXED, INCR, WRAP
- [ ] 突发长度：1-256
- [ ] 突发宽度：1-128 bytes
- [ ] 地址对齐：基于突发宽度
- [ ] Outstanding：支持多事务in-flight
- [ ] Unaligned传输
- [ ] WSTRB掩码操作
- [ ] 原子操作（ATOMIC11/10/01/00）
- [ ] QoS优先级
- [ ] Region标识符
- [ ] Cache属性（ARCACHE/AWCACHE）
- [ ] Prot属性（awprot/arprot）

### AHB协议测试点
- [ ] 突发类型：SINGLE, INCR, WRAP4/8/16
- [ ] 突发长度：1-16 beats
- [ ] 传输类型：NONSEQ, SEQ, IDLE, BUSY
- [ ] HREADY握手
- [ ] HSELx选择
- [ ] HPROT保护属性
- [ ] 主从设备错误响应
- [ ] 默认从机响应

### APB协议测试点
- [ ] 基本读写操作
- [ ] PSEL/PENABLE握手时序
- [ ] PREADY等待状态（APB3）
- [ ] PSLVERR错误响应（APB3）
- [ ] 地址边界覆盖
- [ ] 数据宽度：8/16/32 bits

## 6. 边界值测试点

### 时序边界
- [ ] 最小setup时间
- [ ] 最小hold时间
- [ ] 握手等待周期
- [ ] 响应延迟边界

### 协议边界
- [ ] 最大突发长度
- [ ] 最大数据宽度
- [ ] 地址对齐边界
- [ ] 字节使能边界

### 错误注入
- [ ] 超时错误
- [ ] 协议违例
- [ ] 数据错误
- [ ] 从机错误响应

## 总结

AMBA协议验证要点：
1. **协议一致性** - 严格遵循AMBA规范时序
2. **边界覆盖** - 突发长度/宽度/地址边界
3. **握手信号** - 各协议握手信号正确性
4. **错误处理** - 协议层和系统层错误响应
5. **跨协议桥接** - 多协议系统交互验证