`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/08/2026 10:11:52 PM
// Design Name: 
// Module Name: CPU_Interface_TB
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

module CPU_Interface_TB;

parameter CLK_FREQ               = 50_000_000;
parameter NUM_CHANNELS           = 16;
parameter CHANNEL_WIDTH          = 4;
parameter DATA_BITS              = 8;
parameter FIFO_DEPTH             = 64;
parameter FIFO_DEPTH_WIDTH       = 6;
parameter FIFO_THRESHOLD         = 16;
parameter REG32_OVERTIME_TIMEOUT = 16 * 12 + 20;
parameter REG32_OVERTIME_WIDTH   = 8;
parameter FIFO_OVERTIME_TIMEOUT  = 16 * 12 * 4 + 20;
parameter FIFO_OVERTIME_WIDTH    = 10;
parameter IC_FIFO_DEPTH          = 16;
parameter IC_FIFO_WIDTH          = 3;

localparam [2:0]
    REG_TX_WRITE = 3'h0,
    REG_RX_READ  = 3'h1,
    REG_BAUD     = 3'h2,
    REG_IC_ACK   = 3'h3,
    REG_CONFIG   = 3'h4;

localparam [1:0]
    INT_NULL         = 2'd0,
    RX_THRESHOLD     = 2'd1,
    RX_FIFO_OVERTIME = 2'd2,
    TX_THRESHOLD     = 2'd3;

reg                     clk;
reg                     rst_n;
reg                     cpu_write;
reg                     cpu_read;
reg  [6:0]              cpu_addr;
reg  [31:0]             cpu_write_data;
reg  [2:0]              cpu_write_length;
reg  [2:0]              cpu_baud_select;
reg  [NUM_CHANNELS-1:0] rxd;
reg                     cpu_config_parity_en;
reg                     cpu_config_parity_type;
reg  [1:0]              cpu_config_stop_bits;

wire [31:0]              cpu_read_data;
wire [2:0]               cpu_read_length;
wire                     cpu_read_valid;
wire                     interrupt_request;
wire [NUM_CHANNELS-1:0]  txd;
wire [NUM_CHANNELS-1:0]  frame_err;
wire [NUM_CHANNELS-1:0]  parity_err;

wire                       interrupt_signal;
wire [1:0]                 interrupt_type;
wire [CHANNEL_WIDTH-1:0]   interrupt_channel;
wire [NUM_CHANNELS-1:0]    tx_busy;
wire [NUM_CHANNELS-1:0]    tx_threshold_interrupt;
wire [NUM_CHANNELS-1:0]    rx_threshold_interrupt;
wire [NUM_CHANNELS-1:0]    rx_reg32_overtime_interrupt;
wire [NUM_CHANNELS-1:0]    rx_fifo_overtime_interrupt;

CPU_Interface #(
    .CLK_FREQ               (CLK_FREQ),
    .NUM_CHANNELS           (NUM_CHANNELS),
    .CHANNEL_WIDTH          (CHANNEL_WIDTH),
    .DATA_BITS              (DATA_BITS),
    .FIFO_DEPTH             (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH       (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD         (FIFO_THRESHOLD),
    .REG32_OVERTIME_TIMEOUT (REG32_OVERTIME_TIMEOUT),
    .REG32_OVERTIME_WIDTH   (REG32_OVERTIME_WIDTH),
    .FIFO_OVERTIME_TIMEOUT  (FIFO_OVERTIME_TIMEOUT),
    .FIFO_OVERTIME_WIDTH    (FIFO_OVERTIME_WIDTH),
    .IC_FIFO_DEPTH          (IC_FIFO_DEPTH),
    .IC_FIFO_WIDTH          (IC_FIFO_WIDTH)
) dut (
    .clk                    (clk),
    .rst_n                  (rst_n),
    .cpu_write              (cpu_write),
    .cpu_read               (cpu_read),
    .cpu_addr               (cpu_addr),
    .cpu_write_data         (cpu_write_data),
    .cpu_write_length       (cpu_write_length),
    .cpu_baud_select        (cpu_baud_select),
    .rxd                    (rxd),
    .cpu_config_parity_en   (cpu_config_parity_en),
    .cpu_config_parity_type (cpu_config_parity_type),
    .cpu_config_stop_bits   (cpu_config_stop_bits),

    .cpu_read_data               (cpu_read_data),
    .cpu_read_length             (cpu_read_length),
    .cpu_read_valid              (cpu_read_valid),
    .interrupt_request           (interrupt_request),
    .txd                          (txd),
    .frame_err                    (frame_err),
    .parity_err                   (parity_err),

    .interrupt_signal             (interrupt_signal),
    .interrupt_type               (interrupt_type),
    .interrupt_channel            (interrupt_channel),
    .tx_busy                      (tx_busy),
    .tx_threshold_interrupt       (tx_threshold_interrupt),
    .rx_threshold_interrupt       (rx_threshold_interrupt),
    .rx_reg32_overtime_interrupt  (rx_reg32_overtime_interrupt),
    .rx_fifo_overtime_interrupt   (rx_fifo_overtime_interrupt)
);

initial clk = 1'b0;
always #10 clk = ~clk;     // 50 MHz

integer pass_count;
integer fail_count;

// ===========================================================================
// TASK: Cho N tick baud16_en cua 1 channel
// ===========================================================================
task wait_dut_ticks;
    input integer ch;
    input integer n;
    integer i;
    begin
        for (i = 0; i < n; i = i + 1) begin
            @(posedge clk);
            while (dut.baud16_en[ch] !== 1'b1) @(posedge clk);
        end
    end
endtask

// ===========================================================================
// FUNCTION: Tinh parity bit (0 = even, 1 = odd)
// ===========================================================================
function calc_parity;
    input [7:0] data;
    input       p_type;
    reg xr;
    begin
        xr = ^data;
        calc_parity = p_type ? (~xr) : xr;
    end
endfunction

// ===========================================================================
// TASK: Reset DUT
// ===========================================================================
task do_reset;
    begin
        rst_n                   = 1'b0;
        cpu_write               = 1'b0;
        cpu_read                = 1'b0;
        cpu_addr                = 7'd0;
        cpu_write_data          = 32'd0;
        cpu_write_length        = 3'd0;
        cpu_baud_select         = 3'd0;
        rxd                     = {NUM_CHANNELS{1'b1}};
        cpu_config_parity_en    = 1'b0;
        cpu_config_parity_type  = 1'b0;
        cpu_config_stop_bits    = 2'b01;
        repeat(10) @(posedge clk); #1;
        rst_n = 1'b1;
    end
endtask

// ===========================================================================
// TASK: CPU ghi baud rate cho 1 channel
// ===========================================================================
task cpu_write_baud;
    input [CHANNEL_WIDTH-1:0] ch;
    input [2:0] sel;
    begin
        @(posedge clk); #1;
        cpu_addr        = {ch, REG_BAUD};
        cpu_baud_select = sel;
        cpu_write       = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;
    end
endtask

// ===========================================================================
// TASK: CPU ghi config (parity/stop_bits) cho 1 channel
// ===========================================================================
task cpu_write_config;
    input [CHANNEL_WIDTH-1:0] ch;
    input       p_en;
    input       p_type;
    input [1:0] s_bits;
    begin
        @(posedge clk); #1;
        cpu_addr                = {ch, REG_CONFIG};
        cpu_config_parity_en    = p_en;
        cpu_config_parity_type  = p_type;
        cpu_config_stop_bits    = s_bits;
        cpu_write               = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Kiem tra interrupt_signal/type/channel sau khi ack
// ===========================================================================
task cpu_ack_and_check_irq;
    input [CHANNEL_WIDTH-1:0] exp_channel;
    input [1:0]                exp_type;
    begin
        @(posedge clk); #1;
        cpu_addr  = {4'd0, REG_IC_ACK};
        cpu_write = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;

        if (!interrupt_signal) begin
            $display("[FAIL] interrupt_signal khong len sau cpu_ack");
            fail_count = fail_count + 1;
        end else begin
            if (interrupt_channel === exp_channel) begin
                $display("[PASS] interrupt_channel = %0d (expected = %0d)",
                    interrupt_channel, exp_channel);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] interrupt_channel = %0d (expected = %0d)",
                    interrupt_channel, exp_channel);
                fail_count = fail_count + 1;
            end

            if (interrupt_type === exp_type) begin
                $display("[PASS] interrupt_type = %0d (expected = %0d)",
                    interrupt_type, exp_type);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] interrupt_type = %0d (expected = %0d)",
                    interrupt_type, exp_type);
                fail_count = fail_count + 1;
            end
        end
    end
endtask

// ===========================================================================
// TASK: CPU doc 1 word tu RX FIFO cua 1 channel
// ===========================================================================
task cpu_read_rx;
    input  [CHANNEL_WIDTH-1:0] ch;
    output [31:0]              data_out;
    output [2:0]               length_out;
    integer timeout;
    begin
        $display("--- CPU doc 1 word tu RX CH%0d : 0x%08h (len = %0d) ---", 
            ch, data_out, length_out);

        @(posedge clk); #1;
        cpu_addr = {ch, REG_RX_READ};
        cpu_read = 1'b1;
        @(posedge clk); #1;
        cpu_read = 1'b0;

        timeout = 0;
        while (!cpu_read_valid && timeout < 10) begin
            @(posedge clk); #1;
            timeout = timeout + 1;
        end

        if (!cpu_read_valid) begin
            $display("[FAIL] cpu_read_valid khong len sau khi CPU read");
            fail_count = fail_count + 1;
        end

        else begin
            if (data_out === cpu_read_data) begin
                $display("[PASS] cpu_read_data = 0x%08h (expected = 0x%08h)",
                    cpu_read_data, data_out);
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] cpu_read_data = 0x%08h (expected = 0x%08h)",
                    cpu_read_data, exp_data);
                fail_count = fail_count + 1;
            end

            if (cpu_read_length === length_out) begin
                $display("[PASS] cpu_read_length = %0d (expected = %0d)",
                    cpu_read_length, length_out);
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] cpu_read_length = %0d (expected = %0d)",
                    cpu_read_length, length_out);
                fail_count = fail_count + 1;
            end
        end
    end
endtask

// ===========================================================================
// TASK: Phat 1 UART frame qua rxd[ch]
// ===========================================================================
task send_uart_frame;
    input [CHANNEL_WIDTH-1:0] ch;
    input [7:0] data;
    input       p_en;
    input       p_type;
    input [1:0] s_bits;

    integer t;
    reg par_bit;
    begin
        $display ("--- Phat 1 UART frame qua rxd[CH%0d] : 0x%02h ---", 
            ch, data);

        rxd[ch] = 1'b0;
        wait_dut_ticks(ch, 16);

        for (t = 0; t < DATA_BITS; t = t + 1) begin
            rxd[ch] = data[t];
            wait_dut_ticks(ch, 16);
        end

        if (p_en) begin
            par_bit = calc_parity(data, p_type);
            rxd[ch] = par_bit;
            wait_dut_ticks(ch, 16);
        end

        rxd[ch] = 1'b1;
        if (s_bits == 2'b10) wait_dut_ticks(ch, 32);
        else wait_dut_ticks(ch, 16);
    end
endtask

// ===========================================================================
// TASK: CPU ghi 1 word vao TX FIFO cho 1 channel
// ===========================================================================
task cpu_write_tx;
    input [CHANNEL_WIDTH-1:0] ch;
    input [31:0] data;
    input [2:0]  length;
    begin
        $display("--- CPU ghi 1 word vao TX CH%0d : 0x%08h (len = %0d) ---", 
            ch, data, length);

        @(posedge clk); #1;
        cpu_addr         = {ch, REG_TX_WRITE};
        cpu_write_data   = data;
        cpu_write_length = length;
        cpu_write        = 1'b1;
        @(posedge clk); #1;
        cpu_write        = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Kiem tra 1 UART frame tren txd[ch]
// ===========================================================================
task check_tx_frame;
    input [CHANNEL_WIDTH-1:0] ch;
    input [7:0] exp_data;
    input       exp_p_en;
    input       exp_p_type;
    input [1:0] exp_s_bits;

    integer t;
    reg start_ok, data_ok, parity_ok, stop_ok;
    reg par_bit;
    reg [7:0] received;
    begin
        start_ok  = 1'b0;
        data_ok   = 1'b0;
        parity_ok = 1'b0;
        stop_ok   = 1'b0;
        received  = 8'd0;

        while (txd[ch] != 1'b0) @(posedge clk);
        wait_dut_ticks(ch, 8);
        if (txd[ch] == 1'b0) start_ok = 1'b1;

        for (t = 0; t < DATA_BITS; t = t + 1) begin
            wait_dut_ticks(ch, 16);
            received[t] = txd[ch];
        end
        if (received === exp_data) data_ok = 1'b1;

        if (exp_p_en) begin
            wait_dut_ticks(ch, 16);
            par_bit = calc_parity(exp_data, exp_p_type);
            if (txd[ch] == par_bit) parity_ok = 1'b1;
        end
        else parity_ok = 1'b1;

        if (exp_s_bits == 2'b10) begin
            wait_dut_ticks(ch, 16);
            if (txd[ch] == 1'b1) begin
                wait_dut_ticks(ch, 16);
                if (txd[ch] == 1'b1) stop_ok = 1'b1;
            end
        end
        else begin
            wait_dut_ticks(ch, 16);
            if (txd[ch] == 1'b1) stop_ok = 1'b1;
        end
        wait_dut_ticks(ch, 8);

        if (start_ok) begin
            $display("[PASS] CH%0d 0x%02h: start bit dung", ch, exp_data);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d 0x%02h: start bit sai", ch, exp_data);
            fail_count = fail_count + 1;
        end

        if (data_ok) begin
            $display("[PASS] CH%0d 0x%02h: data bits dung (received = 0x%02h)", ch, exp_data, received);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d 0x%02h: data bits sai (received = 0x%02h)", ch, exp_data, received);
            fail_count = fail_count + 1;
        end

        if (exp_p_en) begin
            if (parity_ok) begin
                $display("[PASS] CH%0d 0x%02h: parity bit dung", ch, exp_data);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] CH%0d 0x%02h: parity bit sai", ch, exp_data);
                fail_count = fail_count + 1;
            end
        end

        if (stop_ok) begin
            $display("[PASS] CH%0d 0x%02h: stop bit(s) dung", ch, exp_data);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d 0x%02h: stop bit(s) sai", ch, exp_data);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// MAIN TEST
// ===========================================================================
initial begin
    $dumpfile("CPU_Interface_TB.vcd");
    $dumpvars(0, CPU_Interface_TB);

    pass_count = 0;
    fail_count = 0;
    do_reset();

    // ======================================================================
    // TC1: CPU ghi baud rate cho TX CH0
    // ======================================================================
    $display("\n=== TC1: CPU ghi baud rate cho TX CH0 ===\n");

    cpu_write_baud(4'd0, 3'd4); 
    cpu_write_tx(4'd0, 32'hDEADBEEF, 3'd4);

    check_tx_frame(4'd0, 8'hEF, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hBE, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hAD, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hDE, 1'b0, 1'b0, 2'b01);

    // ======================================================================
    // TC2: CPU config parity even, 2 stop bit cho TX CH1
    // ======================================================================
    $display("\n=== TC2: CPU config parity even, 2 stop bit cho TX CH1 ===\n");

    cpu_write_baud(4'd1, 3'd3); 
    cpu_write_config(4'd1, 1'b1, 1'b0, 2'b10);
    cpu_write_tx(4'd1, 32'h00006FA5, 3'd2);

    check_tx_frame(4'd1, 8'hA5, 1'b1, 1'b0, 2'b10);
    check_tx_frame(4'd1, 8'h6F, 1'b1, 1'b0, 2'b10);

    // ======================================================================
    // TC3: CPU ghi baud rate cho RX CH2
    // ======================================================================
    $display("\n=== TC3: CPU ghi baud rate cho RX CH2 ===\n");

    // ======================================================================
    // TC4: CPU config parity old, 1 stop bit cho RX CH3
    // ======================================================================
    $display("\n=== TC4: CPU config parity old, 1 stop bit cho RX CH3 ===\n");
/*
    // ======================================================================
    // TC6: Kiem tra tx_threshold_interrupt + interrupt aggregation tren CH0
    // ======================================================================
    $display("\n=== TC6: TX threshold_interrupt tren CH0 + interrupt aggregation ===\n");

    begin : tc6
        integer i6;
        for (i6 = 0; i6 < FIFO_THRESHOLD + 1; i6 = i6 + 1)
            cpu_write_tx(4'd0, {24'hAABB00, i6[7:0]}, 3'd4);
    end

    // Drain bot vai byte de fifo_word_count tut xuong duoi threshold
    check_tx_frame(4'd0, 8'h00, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'h00, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hBB, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hAA, 1'b0, 1'b0, 2'b01);

    // Cho interrupt_request len (latch tu tx_threshold_interrupt[0])
    begin : tc6_wait_irq
        integer cnt6;
        reg     got6;
        got6 = 1'b0;
        cnt6 = 0;
        while (!got6 && cnt6 < 50) begin
            @(posedge clk); #1;
            cnt6 = cnt6 + 1;
            if (interrupt_request) got6 = 1'b1;
        end
        if (got6) begin
            $display("[PASS] interrupt_request len sau tx_threshold_interrupt CH0");
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] interrupt_request khong len sau tx_threshold_interrupt CH0");
            fail_count = fail_count + 1;
        end
    end

    cpu_ack_and_check_irq(4'd0, TX_THRESHOLD);

    @(posedge clk); #1;
    if (interrupt_request === 1'b0) begin
        $display("[PASS] interrupt_request = 0 sau khi ack het");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] interrupt_request = %0b sau khi ack het (expected = 0)", interrupt_request);
        fail_count = fail_count + 1;
    end

    // Doc het FIFO CH0 cho sach truoc TC sau
    begin : tc6_drain
        integer j6;
        for (j6 = 0; j6 < FIFO_THRESHOLD * 4 - 4; j6 = j6 + 1)
            check_tx_frame(4'd0, 8'h00, 1'b0, 1'b0, 2'b01);  // chi can vet xong, gia tri khong check chat
    end
    cpu_write_baud(4'd0, 3'd1);  // tra ve 9600 mac dinh

    // ======================================================================
    // TC7: Reset giua chung - clear toan bo trang thai
    // ======================================================================
    $display("\n=== TC7: Reset giua chung - clear toan bo trang thai ===\n");

    cpu_write_tx(4'd0, 32'hCAFEBABE, 3'd4);

    rst_n = 1'b0;
    repeat(10) @(posedge clk); #1;
    rst_n = 1'b1;
    rxd = {NUM_CHANNELS{1'b1}};

    if (interrupt_request === 1'b0) begin
        $display("[PASS] Sau rst_n giua chung: interrupt_request = 0");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n giua chung: interrupt_request = %0b (expected = 0)", interrupt_request);
        fail_count = fail_count + 1;
    end
*/
    // ======================================================================
    // SUMMARY
    // ======================================================================
    repeat(20) @(posedge clk);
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
