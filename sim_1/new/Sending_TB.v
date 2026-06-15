`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/08/2026 10:11:52 PM
// Design Name: 
// Module Name: Sending_TB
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

module Sending_TB;

parameter DATA_BITS        = 8;
parameter FIFO_DEPTH       = 64;
parameter FIFO_DEPTH_WIDTH = 6;
parameter FIFO_THRESHOLD   = 16;

parameter CLK_FREQ = 50_000_000;
parameter DIV_9600 = CLK_FREQ / (9600 * 16);   // 325

reg         clk;
reg         baud16_en;
reg         rst_n;
reg  [31:0] cpu_data_in;
reg  [2:0]  cpu_data_length;
reg         cpu_write;
reg         parity_en;
reg         parity_type;
reg  [1:0]  stop_bits;

wire        txd;
wire        tx_busy;
wire        threshold_interrupt;
wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count;

Sending #(
    .DATA_BITS        (DATA_BITS),
    .FIFO_DEPTH       (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD   (FIFO_THRESHOLD)
) dut (
    .clk              (clk),
    .baud16_en        (baud16_en),
    .rst_n            (rst_n),
    .cpu_data_in      (cpu_data_in),
    .cpu_data_length  (cpu_data_length),
    .cpu_write        (cpu_write),
    .parity_en        (parity_en),
    .parity_type      (parity_type),
    .stop_bits        (stop_bits),

    .txd              (txd),
    .tx_busy          (tx_busy),
    .threshold_interrupt (threshold_interrupt),
    .fifo_total_count    (fifo_total_count)
);

initial clk = 0;
always #10 clk = ~clk;     // 50 MHz

reg [10:0] baud_counter;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        baud_counter <= 0;
        baud16_en    <= 1'b0;
    end
    else begin
        baud16_en <= 1'b0;
        if (baud_counter == DIV_9600 - 1) begin
            baud_counter <= 0;
            baud16_en    <= 1'b1;
        end
        else
            baud_counter <= baud_counter + 1'b1;
    end
end

integer pass_count;
integer fail_count;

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
// TASK: Cho CPU ghi 1 word vao FIFO
// ===========================================================================
task cpu_write_word;
    input [31:0] data;
    input [2:0]  length;
    begin
        @(posedge clk); #1;
        cpu_data_in     = data;
        cpu_data_length = length;
        cpu_write       = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Cho baud16_en tick N lan
// ===========================================================================
task wait_ticks;
    input integer n;
    integer i;
    begin
        for (i = 0; i < n; i = i + 1) begin
            @(posedge clk);
            while (baud16_en != 1'b1) @(posedge clk);
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra 1 UART frame tren txd
// ===========================================================================
task check_uart_frame;
    input [7:0] exp_data;
    input       exp_parity_en;
    input       exp_parity_type;
    input [1:0] exp_stop_bits;

    integer     t;
    reg         start_ok, data_ok, parity_ok, stop_ok;
    reg         par_bit;
    reg [7:0]   received;

    begin
        $display("--- Kiem tra UART frame: DATA = 0x%02h, parity_en = %0b, parity_type = %0b, stop_bits = %0b ---",
            exp_data, exp_parity_en, exp_parity_type, exp_stop_bits);

        start_ok  = 1'b0;
        data_ok   = 1'b0;
        parity_ok = 1'b0;
        stop_ok   = 1'b0;
        received  = 8'd0;

        while (txd != 1'b0) @(posedge clk);

        wait_ticks(8);
        if (txd == 1'b0) start_ok = 1'b1;

        for (t = 0; t < DATA_BITS; t = t + 1) begin
            wait_ticks(16);
            received[t] = txd;
        end
        if (received === exp_data) data_ok = 1'b1;

        if (exp_parity_en) begin
            wait_ticks(16);
            par_bit = calc_parity(exp_data, exp_parity_type);
            if (txd == par_bit) parity_ok = 1'b1;
        end
        else parity_ok = 1'b1;  

        if (exp_stop_bits == 2'b10) begin
            wait_ticks(16);
            if (txd == 1'b1) begin
                wait_ticks(16);
                if (txd == 1'b1) stop_ok = 1'b1;
            end
        end
        else begin  
            wait_ticks(16);
            if (txd == 1'b1) stop_ok = 1'b1;
        end
        wait_ticks(8);

        if (start_ok) begin
            $display("[PASS] 0x%02h: start bit dung", exp_data);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] 0x%02h: start bit sai (txd = %0b)", exp_data, txd);
            fail_count = fail_count + 1;
        end

        if (data_ok) begin
            $display("[PASS] 0x%02h: data bits dung (received = 0x%02h)", exp_data, received);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] 0x%02h: data bits sai (received = 0x%02h, expected = 0x%02h)",
                exp_data, received, exp_data);
            fail_count = fail_count + 1;
        end

        if (exp_parity_en) begin
            if (parity_ok) begin
                $display("[PASS] 0x%02h: parity bit dung", exp_data);
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] 0x%02h: parity bit sai", exp_data);
                fail_count = fail_count + 1;
            end
        end

        if (stop_ok) begin
            $display("[PASS] 0x%02h: stop bit(s) dung", exp_data);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] 0x%02h: stop bit(s) sai", exp_data);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra txd va tx_busy sau khi gui xong
// ===========================================================================
task check_txd_and_tx_busy;
    input exp_txd;
    input exp_tx_busy;
    begin
        $display("\n--- Kiem tra txd va txd_busy sau khi gui xong ---"); #1;
        if (txd == exp_txd) begin
            $display("[PASS] txd = %0b sau khi gui xong (expected = %0b)", 
                txd, exp_txd);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] txd = %0b sau khi gui xong (expected = %0b)", 
                txd, exp_txd);
            fail_count = fail_count + 1;
        end

        if (tx_busy == exp_tx_busy) begin
            $display("[PASS] tx_busy = %0b sau khi gui xong (expected = %0b)", 
                tx_busy, exp_tx_busy);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] tx_busy = %0b sau khi gui xong (expected = %0b)", 
                tx_busy, exp_tx_busy);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra fifo_total_count
// ===========================================================================
task check_total_count;
    input [FIFO_DEPTH_WIDTH+2:0] exp_count;
    begin
        if (fifo_total_count === exp_count) begin
            $display("[PASS] fifo_total_count = %0d (expected = %0d)",
                fifo_total_count, exp_count);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] fifo_total_count = %0d (expected = %0d)",
                fifo_total_count, exp_count);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra threshold_interrupt 
// ===========================================================================
task check_threshold_interrupt;
    begin
        repeat(3) @(posedge clk); #1;
        if (threshold_interrupt == 1) begin
            $display("[PASS] threshold_interrupt = %0b khi xuong duoi nguong (FIFO_THRESHOLD = %0d)", 
                threshold_interrupt, FIFO_THRESHOLD);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] threshold_interrupt = %0b khi xuong duoi nguong (FIFO_THRESHOLD = %0d)", 
                threshold_interrupt, FIFO_THRESHOLD);
            fail_count = fail_count + 1;
        end

        @(posedge clk); #1;
        if (threshold_interrupt == 0) begin
            $display("[PASS] threshold_interrupt phat dung 1 clk khi duoi nguong (FIFO_THRESHOLD = %0d)", 
                FIFO_THRESHOLD);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] threshold_interrupt phat hon 1 clk khi duoi nguong(FIFO_THRESHOLD = %0d)", 
                FIFO_THRESHOLD);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// MAIN TEST
// ===========================================================================
initial begin
    $dumpfile("Sending_TB.vcd");
    $dumpvars(0, Sending_TB);

    rst_n           = 1'b0;
    cpu_data_in     = 32'd0;
    cpu_data_length = 3'd0;
    cpu_write       = 1'b0;
    parity_en       = 1'b0;
    parity_type     = 1'b0;
    stop_bits       = 2'b01;
    pass_count      = 0;
    fail_count      = 0;

    @(posedge clk); #1;
    rst_n = 1'b1;

    // =======================================================================
    // TC1: Gui 1 word 4 byte, no parity, 1 stop bit
    // =======================================================================
    $display("\n=== TC1: Gui 1 word 4 byte, no parity, 1 stop bit ===");

    parity_en   = 1'b0;
    parity_type = 1'b0;  
    stop_bits   = 2'b01; 

    cpu_write_word(32'hDEADBEEF, 3'd4);
    check_total_count(4);

    check_uart_frame(8'hEF, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hBE, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hAD, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hDE, 1'b0, 1'b0, 2'b01);

    // Sau khi gui xong, txd phai = 1, tx_busy phai = 0
    check_txd_and_tx_busy(1, 0);  

    // =======================================================================
    // TC2: Gui 1 word 2 byte, parity even, 2 stop bits
    // =======================================================================
    $display("\n=== TC2: Gui 1 word 2 byte (0x00001234), parity even, 2 stop bits ===");

    parity_en   = 1'b1;
    parity_type = 1'b0;     // even
    stop_bits   = 2'b10;    // 2 stop bits

    cpu_write_word(32'h00001234, 3'd2);
    check_total_count(2);

    check_uart_frame(8'h34, 1'b1, 1'b0, 2'b10);
    check_uart_frame(8'h12, 1'b1, 1'b0, 2'b10);

    check_txd_and_tx_busy(1, 0); 

    // =======================================================================
    // TC3: Gui 1 word 3 byte, parity odd, 1 stop bit
    // =======================================================================
    $display("\n=== TC3: Gui 1 word 3 byte (0x00AABBCC), parity odd, 1 stop bit ===");

    parity_en   = 1'b1;
    parity_type = 1'b1;     // odd
    stop_bits   = 2'b01;    // 1 stop bits

    cpu_write_word(32'h00AABBCC, 3'd3);
    check_total_count(3);

    check_uart_frame(8'hCC, 1'b1, 1'b1, 2'b01);
    check_uart_frame(8'hBB, 1'b1, 1'b1, 2'b01);
    check_uart_frame(8'hAA, 1'b1, 1'b1, 2'b01);

    check_txd_and_tx_busy(1, 0); 

    // =======================================================================
    // TC4: Ghi nhieu word lien tiep truoc khi TX bat dau gui
    // =======================================================================
    $display("\n=== TC4: Ghi nhieu word lien tiep, no parity, 1 stop bit ===");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    cpu_write_word(32'hAABBCCDD, 3'd4);
    check_total_count(4);
    cpu_write_word(32'h00220044, 3'd3);
    check_total_count(7);
    cpu_write_word(32'h0000FF36, 3'd2);
    check_total_count(9);

    check_uart_frame(8'hDD, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hCC, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hBB, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hAA, 1'b0, 1'b0, 2'b01);

    check_uart_frame(8'h44, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'h00, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'h22, 1'b0, 1'b0, 2'b01);

    check_uart_frame(8'h36, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hFF, 1'b0, 1'b0, 2'b01);

    check_txd_and_tx_busy(1, 0);

    // =======================================================================
    // TC5: Reset giua frame dang phat
    // =======================================================================
    $display("\n=== TC5: Reset giua frame dang phat ===");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    cpu_write_word(32'h89ABCDEF, 3'd4);

    while (txd != 1'b0) @(posedge clk);
    wait_ticks(5);

    rst_n = 1'b0;
    repeat(10) @(posedge clk); #1;
    rst_n = 1'b1;

    // Sau rst_n: txd phai = 1, tx_busy = 0, fifo_total_count = 0
    @(posedge clk); #1;
    if (txd == 1'b1) begin
        $display("[PASS] Sau rst_n: txd = 1 (idle)");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: txd = %0b (expected = 1)", txd);
        fail_count = fail_count + 1;
    end

    if (tx_busy == 1'b0) begin
        $display("[PASS] Sau rst_n: tx_busy = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: tx_busy = %0b (expected = 0)", tx_busy);
        fail_count = fail_count + 1;
    end

    if (fifo_total_count == 0) begin
        $display("[PASS] Sau rst_n: fifo_total_count = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: fifo_total_count = %0d (expected = 0)", fifo_total_count);
        fail_count = fail_count + 1;
    end

    // Gui lai sau reset -> phai hoat dong binh thuong
    cpu_write_word(32'h0000007E, 3'd1);
    check_uart_frame(8'h7E, 1'b0, 1'b0, 2'b01);

    // =======================================================================
    // TC7: Kiem tra threshold_interrupt
    // =======================================================================
    $display("\n=== TC7: Kiem tra threshold_interrupt (FIFO_THRESHOLD = %0d) ===", FIFO_THRESHOLD);

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    begin : write_over_threshold
        integer i;
        cpu_write_word(32'hABCDEF00, 3'd4); 
        for (i = 1; i < FIFO_THRESHOLD + 1; i = i + 1) begin
            cpu_write_word({24'h123400, i[7:0]}, 3'd4);
        end
        $display("Da ghi %0d word, FIFO_THRESHOLD = %0d", i, FIFO_THRESHOLD);
    end

    check_uart_frame(8'h00, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hEF, 1'b0, 1'b0, 2'b01);
    check_uart_frame(8'hCD, 1'b0, 1'b0, 2'b01);
    check_threshold_interrupt();
    check_uart_frame(8'hAB, 1'b0, 1'b0, 2'b01);

    begin : drain_fifo
        integer j;
        for (j = 1; j < FIFO_THRESHOLD * 4 + 1; j = j + 1) begin
            while (txd != 1'b0) @(posedge clk);
            wait_ticks(16 * (DATA_BITS + 1 + 1));
        end
    end
    
    // =======================================================================
    // SUMMARY
    // =======================================================================
    repeat(5) @(posedge clk);
    $display("\n=====================================================");
    $display("  SIMULATION SUMMARY");
    $display("  PASS : %0d", pass_count);
    $display("  FAIL : %0d", fail_count);
    $display("  TOTAL: %0d", pass_count + fail_count);
    if (fail_count == 0)
        $display("  RESULT: ALL TESTS PASSED");
    else
        $display("  RESULT: %0d TEST(S) FAILED - check waveform", fail_count);
    $display("=====================================================");
    $finish;
end

endmodule