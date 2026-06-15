`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/08/2026 10:11:52 PM
// Design Name: 
// Module Name: Receiving_TB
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

module Receiving_TB;

// ===========================================================================
// PARAMETERS
// ===========================================================================
localparam DATA_BITS              = 8;
localparam FIFO_DEPTH             = 16;
localparam FIFO_DEPTH_WIDTH       = 4;
localparam FIFO_THRESHOLD         = 16;
localparam REG32_OVERTIME_TIMEOUT = 262_144;  
localparam REG32_OVERTIME_WIDTH   = 18;
localparam FIFO_OVERTIME_TIMEOUT  = 1_048_576;
localparam FIFO_OVERTIME_WIDTH    = 20;

localparam CLK_FREQ = 50_000_000;
localparam DIV_9600 = CLK_FREQ / (9600 * 16); // = 325

// ===========================================================================
// DUT PORTS
// ===========================================================================
reg         clk;
reg         baud16_en;
reg         rst_n;
reg         rxd;
reg         cpu_read;
reg         parity_en;
reg         parity_type;
reg  [1:0]  stop_bits;

wire [31:0] cpu_data_out;
wire [2:0]  cpu_data_length_out;
wire        threshold_interrupt;
wire        reg32_overtime_interrupt;
wire        fifo_overtime_interrupt;
wire        frame_err;
wire        parity_err;
wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count;

// ===========================================================================
// DUT INSTANTIATION
// ===========================================================================
Receiving #(
    .DATA_BITS              (DATA_BITS),
    .FIFO_DEPTH             (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH       (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD         (FIFO_THRESHOLD),
    .REG32_OVERTIME_TIMEOUT (REG32_OVERTIME_TIMEOUT),
    .REG32_OVERTIME_WIDTH   (REG32_OVERTIME_WIDTH),
    .FIFO_OVERTIME_TIMEOUT  (FIFO_OVERTIME_TIMEOUT),
    .FIFO_OVERTIME_WIDTH    (FIFO_OVERTIME_WIDTH)
) dut (
    .clk                      (clk),
    .baud16_en                (baud16_en),
    .rst_n                    (rst_n),
    .rxd                      (rxd),
    .cpu_read                 (cpu_read),
    .parity_en                (parity_en),
    .parity_type              (parity_type),
    .stop_bits                (stop_bits),
    .cpu_data_out             (cpu_data_out),
    .cpu_data_length_out      (cpu_data_length_out),
    .threshold_interrupt      (threshold_interrupt),
    .reg32_overtime_interrupt (reg32_overtime_interrupt),
    .fifo_overtime_interrupt  (fifo_overtime_interrupt),
    .frame_err                (frame_err),
    .parity_err               (parity_err),
    .fifo_total_count         (fifo_total_count)
);

// ===========================================================================
// CLOCK & BAUD16
// ===========================================================================
initial clk = 1'b0;
always  #10 clk = ~clk;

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

// ===========================================================================
// PASS / FAIL COUNTER
// ===========================================================================
integer pass_count;
integer fail_count;

// ===========================================================================
// MONITOR — chot cac pulse interrupt
// ===========================================================================
reg mon_threshold_int;
reg mon_reg32_ot_int;
reg mon_fifo_ot_int;
reg mon_frame_err;
reg mon_parity_err;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        mon_threshold_int <= 1'b0;
        mon_reg32_ot_int  <= 1'b0;
        mon_fifo_ot_int   <= 1'b0;
        mon_frame_err     <= 1'b0;
        mon_parity_err    <= 1'b0;
    end
    else begin
        if (threshold_interrupt)      mon_threshold_int <= 1'b1;
        if (reg32_overtime_interrupt) mon_reg32_ot_int  <= 1'b1;
        if (fifo_overtime_interrupt)  mon_fifo_ot_int   <= 1'b1;
        if (frame_err)                mon_frame_err     <= 1'b1;
        if (parity_err)               mon_parity_err    <= 1'b1;
    end
end

task clear_mon;
    begin
        mon_threshold_int = 1'b0;
        mon_reg32_ot_int  = 1'b0;
        mon_fifo_ot_int   = 1'b0;
        mon_frame_err     = 1'b0;
        mon_parity_err    = 1'b0;
    end
endtask

// ===========================================================================
// TASK: check
// ===========================================================================
task check;
    input        condition;
    input [255:0] msg;
    begin
        if (condition) begin
            $display("[PASS] %0s", msg);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] %0s", msg);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: wait_ticks — cho N baud16 ticks
// ===========================================================================
task wait_ticks;
    input integer n;
    integer i;
    begin
        for (i = 0; i < n; i = i + 1) begin
            @(posedge clk);
            while (baud16_en !== 1'b1)
                @(posedge clk);
        end
    end
endtask

// ===========================================================================
// TASK: wait_clk — cho N clock cycles
// ===========================================================================
task wait_clk;
    input integer n;
    integer i;
    begin
        for (i = 0; i < n; i = i + 1)
            @(posedge clk);
        #1;
    end
endtask

// ===========================================================================
// FUNCTION: calc_parity (0=even, 1=odd)
// ===========================================================================
function calc_parity;
    input [7:0] data;
    input       ptype;
    reg xr;
    begin
        xr = ^data;
        calc_parity = ptype ? (~xr) : xr;
    end
endfunction

// ===========================================================================
// TASK: send_uart_frame — phat 1 UART frame hoan chinh tren rxd
// ===========================================================================
task send_uart_frame;
    input [7:0] data;
    input       par_en;
    input       par_type;
    input [1:0] num_stop;
    integer     b;
    reg         par_bit;
    begin
        par_bit = calc_parity(data, par_type);
        rxd = 1'b0;
        wait_ticks(16);
        for (b = 0; b < 8; b = b + 1) begin
            rxd = data[b];
            wait_ticks(16);
        end
        if (par_en) begin
            rxd = par_bit;
            wait_ticks(16);
        end
        rxd = 1'b1;
        if (num_stop == 2'b10) wait_ticks(32);
        else                   wait_ticks(16);
    end
endtask

// ===========================================================================
// TASK: do_cpu_read
// ===========================================================================
task do_cpu_read;
    begin
        @(posedge clk); #1;
        cpu_read = 1'b1;
        @(posedge clk); #1;
        cpu_read = 1'b0;
    end
endtask

// ===========================================================================
// TASK: do_reset
// ===========================================================================
task do_reset;
    begin
        rst_n    = 1'b0;
        rxd      = 1'b1;
        cpu_read = 1'b0;
        repeat(4) @(posedge clk);
        #1;
        rst_n = 1'b1;
        @(posedge clk); #1;
        clear_mon;
    end
endtask

// ===========================================================================
// MAIN TEST
// ===========================================================================
integer b;

initial begin
    $dumpfile("Receiving_TB.vcd");
    $dumpvars(0, Receiving_TB);

    rst_n       = 1'b0;
    rxd         = 1'b1;
    cpu_read    = 1'b0;
    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;
    pass_count  = 0;
    fail_count  = 0;
    clear_mon;

    @(posedge clk); #1;
    rst_n = 1'b1;
    wait_clk(5);

    // =======================================================================
    // TC1: Trang thai sau reset
    // =======================================================================
    $display("\n===== TC1: Trang thai sau reset =====");
    do_reset;
    wait_clk(2);

    check(fifo_total_count         == 0,     "TC1 fifo_total_count = 0 sau reset");
    check(threshold_interrupt      === 1'b0, "TC1 threshold_interrupt = 0 sau reset");
    check(reg32_overtime_interrupt === 1'b0, "TC1 reg32_overtime_interrupt = 0 sau reset");
    check(fifo_overtime_interrupt  === 1'b0, "TC1 fifo_overtime_interrupt = 0 sau reset");
    check(frame_err                === 1'b0, "TC1 frame_err = 0 sau reset");
    check(parity_err               === 1'b0, "TC1 parity_err = 0 sau reset");

    // =======================================================================
    // TC2: No parity, 1 stop — nhan 1 byte 0x55, doi reg32 overtime flush
    // =======================================================================
    $display("\n===== TC2: No parity, 1 stop — nhan 1 byte 0x55, doi overtime =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b01;

    send_uart_frame(8'h55, 0, 0, 2'b01);
    wait_clk(REG32_OVERTIME_TIMEOUT + 20);

    check(mon_reg32_ot_int === 1'b1, "TC2 reg32_overtime_interrupt = 1");
    wait_clk(5);

    do_cpu_read;
    wait_clk(3);
    check(cpu_data_length_out === 3'd1, "TC2 cpu_data_length_out = 1");
    check(cpu_data_out[7:0]   === 8'h55, "TC2 cpu_data_out[7:0] = 0x55");
    check(fifo_total_count    == 0,      "TC2 fifo_total_count = 0 sau read");

    // =======================================================================
    // TC3: No parity, 1 stop — nhan 4 byte lien tiep → flush vao FIFO RAM
    // =======================================================================
    $display("\n===== TC3: No parity, 1 stop — nhan 4 byte (0xAA 0xBB 0xCC 0xDD) =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b01;

    send_uart_frame(8'hAA, 0, 0, 2'b01);
    send_uart_frame(8'hBB, 0, 0, 2'b01);
    send_uart_frame(8'hCC, 0, 0, 2'b01);
    send_uart_frame(8'hDD, 0, 0, 2'b01);
    wait_clk(20);

    check(fifo_total_count == 5'd4, "TC3 fifo_total_count = 4 sau 4 byte");

    do_cpu_read;
    wait_clk(3);
    check(cpu_data_length_out === 3'd4,  "TC3 cpu_data_length_out = 4");
    check(cpu_data_out === 32'hDDCCBBAA, "TC3 cpu_data_out = 0xDDCCBBAA");
    check(fifo_total_count    == 0,      "TC3 fifo_total_count = 0 sau read");

    // =======================================================================
    // TC4: No parity, 2 stop bits — nhan 0xB7
    // =======================================================================
    $display("\n===== TC4: No parity, 2 stop bits — nhan 0xB7 =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b10;

    send_uart_frame(8'hB7, 0, 0, 2'b10);
    wait_clk(REG32_OVERTIME_TIMEOUT + 20);

    do_cpu_read;
    wait_clk(3);
    check(cpu_data_length_out === 3'd1,   "TC4 cpu_data_length_out = 1");
    check(cpu_data_out[7:0]   === 8'hB7,  "TC4 cpu_data_out[7:0] = 0xB7");

    // =======================================================================
    // TC5: Even parity dung — nhan 0xA5, 0x3C
    // =======================================================================
    $display("\n===== TC5: Even parity dung — nhan 0xA5, 0x3C =====");
    do_reset;
    parity_en   = 1'b1;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    send_uart_frame(8'hA5, 1, 0, 2'b01);
    send_uart_frame(8'h3C, 1, 0, 2'b01);
    wait_clk(REG32_OVERTIME_TIMEOUT + 20);

    check(mon_parity_err === 1'b0, "TC5 khong co parity_err");
    wait_clk(5);

    do_cpu_read;
    wait_clk(3);
    check(cpu_data_length_out === 3'd2,     "TC5 cpu_data_length_out = 2");
    check(cpu_data_out[15:0]  === 16'h3CA5, "TC5 cpu_data_out[15:0] = 0x3CA5");

    // =======================================================================
    // TC6: Odd parity dung — nhan 0x81, 0x7E
    // =======================================================================
    $display("\n===== TC6: Odd parity dung — nhan 0x81, 0x7E =====");
    do_reset;
    parity_en   = 1'b1;
    parity_type = 1'b1;
    stop_bits   = 2'b01;

    send_uart_frame(8'h81, 1, 1, 2'b01);
    send_uart_frame(8'h7E, 1, 1, 2'b01);
    wait_clk(REG32_OVERTIME_TIMEOUT + 20);

    check(mon_parity_err === 1'b0, "TC6 khong co parity_err");
    wait_clk(5);

    do_cpu_read;
    wait_clk(3);
    check(cpu_data_length_out === 3'd2,     "TC6 cpu_data_length_out = 2");
    check(cpu_data_out[15:0]  === 16'h7E81, "TC6 cpu_data_out[15:0] = 0x7E81");

    // =======================================================================
    // TC7: Parity error — parity bit sai, du lieu phai bi huy
    // =======================================================================
    $display("\n===== TC7: Parity error — parity bit sai =====");
    do_reset;
    parity_en   = 1'b1;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    rxd = 1'b0; wait_ticks(16);
    for (b = 0; b < 8; b = b + 1) begin
        rxd = (8'h47 >> b) & 1;
        wait_ticks(16);
    end
    rxd = ~calc_parity(8'h47, 1'b0);  // parity SAI
    wait_ticks(16);
    rxd = 1'b1; wait_ticks(16);
    wait_clk(10);

    check(mon_parity_err   === 1'b1, "TC7 parity_err = 1");
    check(fifo_total_count == 0,     "TC7 fifo_total_count = 0 (du lieu bi huy)");

    // Recover
    send_uart_frame(8'h47, 1, 0, 2'b01);
    wait_clk(REG32_OVERTIME_TIMEOUT + 20);
    do_cpu_read; wait_clk(3);
    check(cpu_data_out[7:0] === 8'h47, "TC7 recover: nhan dung 0x47");

    // =======================================================================
    // TC8: Frame error — stop bit = 0
    // =======================================================================
    $display("\n===== TC8: Frame error — stop bit = 0 =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b01;

    rxd = 1'b0; wait_ticks(16);
    for (b = 0; b < 8; b = b + 1) begin
        rxd = (8'hF0 >> b) & 1;
        wait_ticks(16);
    end
    rxd = 1'b0;  // stop bit SAI
    wait_ticks(16);
    rxd = 1'b1;
    wait_clk(10);

    check(mon_frame_err    === 1'b1, "TC8 frame_err = 1");
    check(fifo_total_count == 0,     "TC8 fifo_total_count = 0 (frame bi huy)");

    // Recover
    send_uart_frame(8'hA3, 0, 0, 2'b01);
    wait_clk(REG32_OVERTIME_TIMEOUT + 20);
    do_cpu_read; wait_clk(3);
    check(cpu_data_out[7:0] === 8'hA3, "TC8 recover: nhan dung 0xA3");

    // =======================================================================
    // TC9: Glitch start bit — rxd len 1 truoc tick 7
    // =======================================================================
    $display("\n===== TC9: Glitch start bit — phai bi bo qua =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b01;

    rxd = 1'b0; wait_ticks(4);
    rxd = 1'b1; wait_ticks(20);
    check(fifo_total_count == 0, "TC9 glitch khong tao data trong FIFO");

    send_uart_frame(8'hC3, 0, 0, 2'b01);
    wait_clk(REG32_OVERTIME_TIMEOUT + 20);
    do_cpu_read; wait_clk(3);
    check(cpu_data_out[7:0] === 8'hC3, "TC9 recover: nhan dung 0xC3");

    // =======================================================================
    // TC10: Threshold interrupt — nhan 8 byte (2 words >= FIFO_THRESHOLD)
    // =======================================================================
    $display("\n===== TC10: Threshold interrupt =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b01;

    send_uart_frame(8'h01, 0, 0, 2'b01);
    send_uart_frame(8'h02, 0, 0, 2'b01);
    send_uart_frame(8'h03, 0, 0, 2'b01);
    send_uart_frame(8'h04, 0, 0, 2'b01);
    wait_clk(20);
    send_uart_frame(8'h05, 0, 0, 2'b01);
    send_uart_frame(8'h06, 0, 0, 2'b01);
    send_uart_frame(8'h07, 0, 0, 2'b01);
    send_uart_frame(8'h08, 0, 0, 2'b01);
    wait_clk(20);

    check(mon_threshold_int === 1'b1, "TC10 threshold_interrupt = 1 khi >= FIFO_THRESHOLD");

    do_cpu_read; wait_clk(3);
    do_cpu_read; wait_clk(3);
    check(fifo_total_count == 0, "TC10 fifo_total_count = 0 sau 2 cpu_read");

    // =======================================================================
    // TC11: Reg32 overtime interrupt — 3 byte doi timeout
    // =======================================================================
    $display("\n===== TC11: Reg32 overtime interrupt (3 byte) =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b01;

    send_uart_frame(8'hDE, 0, 0, 2'b01);
    send_uart_frame(8'hAD, 0, 0, 2'b01);
    send_uart_frame(8'hBE, 0, 0, 2'b01);
    wait_clk(REG32_OVERTIME_TIMEOUT + 30);

    check(mon_reg32_ot_int === 1'b1, "TC11 reg32_overtime_interrupt = 1");
    wait_clk(5);

    do_cpu_read; wait_clk(3);
    check(cpu_data_length_out === 3'd3,       "TC11 cpu_data_length_out = 3");
    check(cpu_data_out[23:0]  === 24'hBEADDE, "TC11 cpu_data_out[23:0] = 0xBEADDE");

    // =======================================================================
    // TC12: FIFO overtime interrupt — 1 word duoi threshold, khong doc
    // =======================================================================
    $display("\n===== TC12: FIFO overtime interrupt =====");
    do_reset;
    parity_en = 1'b0;
    stop_bits = 2'b01;

    send_uart_frame(8'hAB, 0, 0, 2'b01);
    send_uart_frame(8'hCD, 0, 0, 2'b01);
    send_uart_frame(8'hEF, 0, 0, 2'b01);
    send_uart_frame(8'h12, 0, 0, 2'b01);
    wait_clk(20);  // flush vao FIFO RAM

    wait_clk(FIFO_OVERTIME_TIMEOUT + 30);
    check(mon_fifo_ot_int === 1'b1, "TC12 fifo_overtime_interrupt = 1 sau timeout");

    // =======================================================================
    // TC13: Reset giua chung — FIFO phai sach, phuc hoi binh thuong
    // =======================================================================
    $display("\n===== TC13: Reset giua chung, phuc hoi sau reset =====");
    parity_en = 1'b0;
    stop_bits = 2'b01;

    rxd = 1'b0; wait_ticks(8);  // dang giua DATA state
    rst_n = 1'b0;
    repeat(4) @(posedge clk); #1;
    rst_n = 1'b1;
    @(posedge clk); #1;
    clear_mon;
    wait_clk(5);

    check(fifo_total_count == 0, "TC13 fifo_total_count = 0 sau reset");

    rxd = 1'b1;
    send_uart_frame(8'h5A, 0, 0, 2'b01);
    send_uart_frame(8'hA5, 0, 0, 2'b01);
    send_uart_frame(8'hF0, 0, 0, 2'b01);
    send_uart_frame(8'h0F, 0, 0, 2'b01);
    wait_clk(20);

    do_cpu_read; wait_clk(3);
    check(cpu_data_length_out === 3'd4,  "TC13 recover: cpu_data_length_out = 4");
    check(cpu_data_out === 32'h0FF0A55A, "TC13 recover: cpu_data_out = 0x0FF0A55A");

    // =======================================================================
    // TC14: Parity odd, 2 stop — nhan 4 byte lien tiep
    // =======================================================================
    $display("\n===== TC14: Parity odd, 2 stop — nhan 4 byte lien tiep =====");
    do_reset;
    parity_en   = 1'b1;
    parity_type = 1'b1;
    stop_bits   = 2'b10;

    send_uart_frame(8'hEF, 1, 1, 2'b10);
    send_uart_frame(8'h65, 1, 1, 2'b10);
    send_uart_frame(8'hA8, 1, 1, 2'b10);
    send_uart_frame(8'h19, 1, 1, 2'b10);
    wait_clk(20);

    check(mon_parity_err   === 1'b0, "TC14 khong co parity_err");
    check(fifo_total_count == 5'd4,  "TC14 fifo_total_count = 4");

    do_cpu_read; wait_clk(3);
    check(cpu_data_length_out === 3'd4,  "TC14 cpu_data_length_out = 4");
    check(cpu_data_out === 32'h19A865EF, "TC14 cpu_data_out = 0x19A865EF");

    // =======================================================================
    // TC15: cpu_read khi FIFO rong — output khong doi
    // =======================================================================
    $display("\n===== TC15: cpu_read khi FIFO rong =====");
    do_reset;
    wait_clk(3);

    do_cpu_read; wait_clk(3);
    check(cpu_data_length_out === 3'd0, "TC15 cpu_data_length_out giu = 0 khi FIFO rong");

    // =======================================================================
    // SUMMARY
    // =======================================================================
    wait_clk(10);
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
