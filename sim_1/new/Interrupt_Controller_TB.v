`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/03/2026 06:41:56 PM
// Design Name: 
// Module Name: Interrupt_Controller_TB
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module Interrupt_Controller_TB;

parameter NUM_CHANNELS  = 16;
parameter CHANNEL_WIDTH = 4;
parameter IC_FIFO_DEPTH = 16;
parameter IC_FIFO_WIDTH = 3;

localparam [1:0]
    INT_NULL            = 2'd0,
    RX_THRESHOLD        = 2'd1,
    RX_FIFO_OVERTIME    = 2'd2,
    TX_THRESHOLD        = 2'd3;

reg                         clk;
reg                         rst_n;
reg                         cpu_ack;
reg  [NUM_CHANNELS-1:0]     rx_threshold_interrupt;
reg  [NUM_CHANNELS-1:0]     rx_fifo_overtime_interrupt;
reg  [NUM_CHANNELS-1:0]     tx_threshold_interrupt;

wire                        interrupt_signal;
wire [1:0]                  interrupt_type;
wire [CHANNEL_WIDTH-1:0]    interrupt_channel;

Interrupt_Controller #(
    .NUM_CHANNELS  (NUM_CHANNELS),
    .CHANNEL_WIDTH (CHANNEL_WIDTH),
    .IC_FIFO_DEPTH (IC_FIFO_DEPTH),
    .IC_FIFO_WIDTH (IC_FIFO_WIDTH)
) u_dut (
    .clk                        (clk),
    .rst_n                      (rst_n),
    .cpu_ack                    (cpu_ack),
    .rx_threshold_interrupt     (rx_threshold_interrupt),
    .rx_fifo_overtime_interrupt (rx_fifo_overtime_interrupt),
    .tx_threshold_interrupt     (tx_threshold_interrupt),

    .interrupt_signal           (interrupt_signal),
    .interrupt_type             (interrupt_type),
    .interrupt_channel          (interrupt_channel)
);

initial clk = 1'b0;
always #10 clk = ~clk;     // 50 MHz

integer pass_count;
integer fail_count;

// ===========================================================================
// TASK: Cho N cycle
// ===========================================================================
task wait_clk;
    input integer n;
    integer i;
    begin
        for (i = 0; i < n; i = i + 1)
            @(posedge clk);
    end
endtask

// ===========================================================================
// TASK: Reset DUT
// ===========================================================================
task do_reset;
    begin
        rst_n                      = 1'b0;
        cpu_ack                    = 1'b0;
        rx_threshold_interrupt     = {NUM_CHANNELS{1'b0}};
        rx_fifo_overtime_interrupt = {NUM_CHANNELS{1'b0}};
        tx_threshold_interrupt     = {NUM_CHANNELS{1'b0}};
        repeat(10) @(posedge clk); #1;
        rst_n = 1'b1;
    end
endtask

// ===========================================================================
// TASK: Phat 1 cycle interrupt
// ===========================================================================
task send_interrupt;
    input [NUM_CHANNELS-1:0] rx_thr;
    input [NUM_CHANNELS-1:0] rx_fov;
    input [NUM_CHANNELS-1:0] tx_thr;
    begin
        @(posedge clk); #1;
        rx_threshold_interrupt     = rx_thr;
        rx_fifo_overtime_interrupt = rx_fov;
        tx_threshold_interrupt     = tx_thr;
        @(posedge clk); #1;
        rx_threshold_interrupt     = {NUM_CHANNELS{1'b0}};
        rx_fifo_overtime_interrupt = {NUM_CHANNELS{1'b0}};
        tx_threshold_interrupt     = {NUM_CHANNELS{1'b0}};
    end
endtask

// ===========================================================================
// TASK: CPU ack va nhan interrupt
// ===========================================================================
task cpu_ack_and_check;
    input [CHANNEL_WIDTH-1:0] exp_channel;
    input [1:0]               exp_type;
    reg signal_ok, channel_ok, type_ok;
    
    begin
        @(posedge clk); #1;
        cpu_ack = 1'b1;
        @(posedge clk); #1;
        cpu_ack = 1'b0;

        signal_ok  = interrupt_signal;
        channel_ok = signal_ok ? (interrupt_channel === exp_channel) : 1'b1;
        type_ok    = signal_ok ? (interrupt_type === exp_type)       : 1'b1;
        
        if (signal_ok && channel_ok && type_ok) begin
            $display("[PASS] CPU ack nhan interrupt CH%0d dung (type = %0d)", 
                exp_channel, exp_type);
            pass_count = pass_count + 1;
        end
        else begin
            if (!signal_ok)
                $display("[FAIL] interrupt_signal khong len sau cpu_ack");
            if (!channel_ok)
                $display("[FAIL] interrupt_channel = %0d (expected = %0d)",
                    interrupt_channel, exp_channel);
            if (!type_ok)
                $display("[FAIL] interrupt_type = %0d (expected = %0d)",
                    interrupt_type, exp_type);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra interrupt_signal khi chua CPU ack
// ===========================================================================
task check_interrupt;    
    integer i;
    reg unexpected;

    begin
        unexpected = 1'b0;
        for (i = 0; i < 10; i = i + 1) begin
            @(posedge clk); #1;
            if (interrupt_signal == 1'b1) unexpected = 1'b1;
        end

        if (unexpected == 1'b0) begin
            $display("[PASS] Khong co interrupt_signal khi CPU chua ack trong 10 cycle");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] interrupt_signal = 1 khi CPU chua ack trong 10 cycle");
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// MAIN TEST
// ===========================================================================
initial begin
    $dumpfile("Interrupt_Controller_TB.vcd");
    $dumpvars(0, Interrupt_Controller_TB);

    pass_count = 0;
    fail_count = 0;

    $display("========================================================");
    $display("  TESTBENCH: Interrupt_Controller");
    $display("========================================================");

    // =====================================================================
    // TC1: Reset kiem tra trang thai khoi dau
    // =====================================================================
    $display("\n=== TC1: Reset - Kiem tra trang thai khoi dau ===\n");
    do_reset;

    if (interrupt_signal === 1'b0) begin
        $display("[PASS] Sau rst_n: interrupt_signal = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: interrupt_signal = %0b (expected = 0)", 
            interrupt_signal);
        fail_count = fail_count + 1;
    end

    if (interrupt_type === INT_NULL) begin
        $display("[PASS] Sau rst_n: interrupt_type = INT_NULL");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: interrupt_type = %0d (expected = 0)", 
            interrupt_type);
        fail_count = fail_count + 1;
    end

    if (interrupt_channel === 4'd0) begin
        $display("[PASS] Sau rst_n: interrupt_channel = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: interrupt_channel = %0d (expected = 0)", 
            interrupt_channel);
        fail_count = fail_count + 1;
    end

    // =====================================================================
    // TC2: Kiem tra ngat khi 1 channel phat
    // =====================================================================
    $display("\n=== TC2: Kiem tra ngat khi channel phat (CH3) ===\n");

    send_interrupt(16'h0008, 16'h0000, 16'h0000);
    cpu_ack_and_check(4'd3, RX_THRESHOLD);
    check_interrupt();

    // =====================================================================
    // TC3: Kiem tra ngat khi nhieu channel phat
    // =====================================================================
    $display("\n=== TC3: Kiem tra ngat khi nhieu channel phat (CH1, CH7, CH12) ===\n");

    send_interrupt(16'h0002, 16'h0080, 16'h1000);
    cpu_ack_and_check(4'd1, RX_THRESHOLD);
    cpu_ack_and_check(4'd7, RX_FIFO_OVERTIME);
    cpu_ack_and_check(4'd12, TX_THRESHOLD);
    check_interrupt();

    // =====================================================================
    // TC4: Tat ca 16 channel co interrupt cung luc
    // =====================================================================
    $display("\n=== TC4: Tat ca 16 channel co interrupt cung luc ===\n");

    send_interrupt(16'hFFFF, 16'h0000, 16'h0000);

    begin : read_interrupt
        integer i;
        for (i = 0; i < NUM_CHANNELS; i = i + 1) begin
            cpu_ack_and_check(i[CHANNEL_WIDTH-1:0], RX_THRESHOLD);
        end
    end
    check_interrupt();

    // =====================================================================
    // TC5: Kiem tra ngat khi chua CPU ack
    // =====================================================================
    $display("\n=== TC5: Kiem tra ngat khi chua CPU ack ===\n");

    send_interrupt(16'h0010, 16'h0000, 16'h0000);  // CH4
    check_interrupt();

    cpu_ack_and_check(4'd4, RX_THRESHOLD);
    check_interrupt();

    // =====================================================================
    // TC6: Kiem tra khi co ngat phat trong 2 cycle lien tiep
    // =====================================================================
    $display("\n=== TC6: Kiem tra khi co ngat phat trong 2 cycle lien tiep ===\n");

    send_interrupt(16'h8000, 16'h0000, 16'h0000);  // CH15
    send_interrupt(16'h0000, 16'h0000, 16'h0010);  // CH4

    cpu_ack_and_check(4'd15, RX_THRESHOLD);
    cpu_ack_and_check(4'd4, TX_THRESHOLD);
    check_interrupt();

    // =====================================================================
    // TC7: Reset giua chung - xoa toan bo trang thai
    // =====================================================================
    $display("\n=== TC7: Reset giua chung - xoa toan bo trang thai ===\n");

    send_interrupt(16'h00F0, 16'h0000, 16'h0000);  // CH4 den CH7
    cpu_ack_and_check(4'd4, RX_THRESHOLD);
    do_reset;

    if (interrupt_signal === 1'b0) begin
        $display("[PASS] Sau rst_n giua chung: interrupt_signal = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n giua chung: interrupt_signal = %0b (expected = 0)",
            interrupt_signal);
        fail_count = fail_count + 1;
    end

    // =====================================================================
    // TC8: Kiem tra khi chi kenh CH0 và CH5 co nhat
    // =====================================================================
    $display("\n=== TC8: Kiem tra khi chi kenh CH0 va CH5 co ngat ===\n");

    send_interrupt(16'h0000, 16'h0000, 16'h8001);  // CH0 + CH15
    cpu_ack_and_check(4'd0,  TX_THRESHOLD);
    cpu_ack_and_check(4'd15, TX_THRESHOLD);
    check_interrupt();

    // =====================================================================
    // TC9: Kiem tra FIFO full
    // =====================================================================
    $display("\n=== TC9: Kiem tra FIFO full ===\n");

    begin : write_fifo_full
        integer j;
        for (j = 0; j < IC_FIFO_DEPTH; j = j + 1) begin
            send_interrupt(1 << (j % NUM_CHANNELS), 16'h0000, 16'h0000);
        end
    end

    // Gui them 1 snapshot - phai bi drop vi FIFO da full
    send_interrupt(16'hFFFF, 16'h0000, 16'h0000);

    begin : read_fifo_full
        integer m;
        for (m = 0; m < IC_FIFO_DEPTH; m = m + 1) begin
            cpu_ack_and_check(m[CHANNEL_WIDTH-1:0], RX_THRESHOLD);
        end
    end

    @(posedge clk); #1;
    cpu_ack = 1'b1;
    @(posedge clk); #1;
    cpu_ack = 1'b0;

    if (interrupt_signal === 1'b0) begin
        $display("[PASS] Snapshot thu 17 bi drop dung (FIFO full, khong con row de ack)");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Snapshot thu 17 KHONG bi drop (interrupt_signal = 1, channel = %0d, type = %0d)",
            interrupt_channel, interrupt_type);
        fail_count = fail_count + 1;
    end
    check_interrupt();

    // =====================================================================
    // TC10: Giu cpu_ack = 1 lien tuc - doc nhieu interrupt
    // =====================================================================
    $display("\n=== TC10: Giu cpu_ack = 1 lien tuc - doc nhieu interrupt ===\n");

    send_interrupt(16'h0204, 16'h0000, 16'h2000);  // CH2, CH9, CH13
    $display("CPU ack nhan interrupt CH2, CH9, CH13");
    @(posedge clk); #1;
    cpu_ack = 1'b1;
    wait_clk(3); #1;
    cpu_ack = 1'b0;
    check_interrupt();

    // =====================================================================
    // SUMMARY
    // =====================================================================
    wait_clk(10);
    $display("\n========================================================");
    $display("  SIMULATION SUMMARY");
    $display("  PASS : %0d", pass_count);
    $display("  FAIL : %0d", fail_count);
    $display("  TOTAL: %0d", pass_count + fail_count);
    if (fail_count == 0)
        $display("  RESULT: ALL TESTS PASSED !!!");
    else
        $display("  RESULT: %0d TEST(S) FAILED - check waveform", fail_count);
    $display("========================================================");
    $finish;
end

endmodule
