`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/27/2026 10:56:43 PM
// Design Name: 
// Module Name: Receiving_FIFOS_TB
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

module Receiving_FIFOS_TB;

// ===========================================================================
// PARAMETERS — dung gia tri nho de simulation nhanh
// ===========================================================================
localparam FIFO_DEPTH             = 16;
localparam FIFO_DEPTH_WIDTH       = 4;
localparam FIFO_THRESHOLD         = 16;
localparam REG32_OVERTIME_TIMEOUT = 262_144;  
localparam REG32_OVERTIME_WIDTH   = 18;
localparam FIFO_OVERTIME_TIMEOUT  = 1_048_576;
localparam FIFO_OVERTIME_WIDTH    = 20;

// ===========================================================================
// DUT PORTS
// ===========================================================================
reg        clk;
reg        rst_n;
reg  [7:0] fifo_data;
reg        fifo_en;
reg        cpu_read;

wire [31:0] cpu_data_out;
wire [2:0]  cpu_data_length_out;
wire        threshold_interrupt;
wire        reg32_overtime_interrupt;
wire        fifo_overtime_interrupt;
wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count;

// ===========================================================================
// DUT INSTANTIATION
// ===========================================================================
Receiving_FIFOS #(
    .FIFO_DEPTH             (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH       (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD         (FIFO_THRESHOLD),
    .REG32_OVERTIME_TIMEOUT (REG32_OVERTIME_TIMEOUT),
    .REG32_OVERTIME_WIDTH   (REG32_OVERTIME_WIDTH),
    .FIFO_OVERTIME_TIMEOUT  (FIFO_OVERTIME_TIMEOUT),
    .FIFO_OVERTIME_WIDTH    (FIFO_OVERTIME_WIDTH)
) dut (
    .clk                      (clk),
    .rst_n                    (rst_n),
    .fifo_data                (fifo_data),
    .fifo_en                  (fifo_en),
    .cpu_read                 (cpu_read),
    .cpu_data_out             (cpu_data_out),
    .cpu_data_length_out      (cpu_data_length_out),
    .threshold_interrupt      (threshold_interrupt),
    .reg32_overtime_interrupt (reg32_overtime_interrupt),
    .fifo_overtime_interrupt  (fifo_overtime_interrupt),
    .fifo_total_count         (fifo_total_count)
);

// ===========================================================================
// CLOCK
// ===========================================================================
initial clk = 1'b0;
always  #10 clk = ~clk;  // 50 MHz

// ===========================================================================
// PASS / FAIL COUNTER
// ===========================================================================
integer pass_count;
integer fail_count;

// ===========================================================================
// MONITOR — chot cac pulse interrupt trong cung 1 clk
// ===========================================================================
reg mon_threshold_int;
reg mon_reg32_ot_int;
reg mon_fifo_ot_int;

always @(posedge clk) begin
    if (threshold_interrupt)      mon_threshold_int <= 1'b1;
    if (reg32_overtime_interrupt) mon_reg32_ot_int  <= 1'b1;
    if (fifo_overtime_interrupt)  mon_fifo_ot_int   <= 1'b1;
end

task clear_mon;
    begin
        mon_threshold_int = 1'b0;
        mon_reg32_ot_int  = 1'b0;
        mon_fifo_ot_int   = 1'b0;
    end
endtask

// ===========================================================================
// TASK: reset DUT
// ===========================================================================
task do_reset;
    begin
        rst_n    = 1'b0;
        fifo_en  = 1'b0;
        fifo_data= 8'd0;
        cpu_read = 1'b0;
        repeat(4) @(posedge clk);
        #1;
        rst_n = 1'b1;
        @(posedge clk); #1;
        clear_mon;
    end
endtask

// ===========================================================================
// TASK: gui 1 byte vao FIFO buffer (1-cycle pulse)
// ===========================================================================
task push_byte;
    input [7:0] data;
    begin
        @(posedge clk); #1;
        fifo_data = data;
        fifo_en   = 1'b1;
        @(posedge clk); #1;
        fifo_en   = 1'b0;
        fifo_data = 8'd0;
    end
endtask

// ===========================================================================
// TASK: do 1 cpu_read (1-cycle pulse)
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
// TASK: wait N clock cycles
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
// TASK: CHECK GENERIC
// ===========================================================================
task check;
    input        condition;
    input [127:0] msg;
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
// MAIN TEST
// ===========================================================================
initial begin
    $dumpfile("Receiving_FIFOS_TB.vcd");
    $dumpvars(0, Receiving_FIFOS_TB);

    pass_count = 0;
    fail_count = 0;
    rst_n      = 1'b0;
    fifo_en    = 1'b0;
    fifo_data  = 8'd0;
    cpu_read   = 1'b0;
    clear_mon;

    @(posedge clk); #1;
    rst_n = 1'b1;

    // =======================================================================
    // TC1: Reset — kiem tra trang thai khoi dong
    // =======================================================================
    $display("\n===== TC1: Kiem tra trang thai sau reset =====");
    do_reset;
    wait_clk(2);

    check(fifo_total_count == 0,               "TC1 fifo_total_count = 0 sau reset");
    check(threshold_interrupt      === 1'b0,   "TC1 threshold_interrupt = 0 sau reset");
    check(reg32_overtime_interrupt === 1'b0,   "TC1 reg32_overtime_interrupt = 0 sau reset");
    check(fifo_overtime_interrupt  === 1'b0,   "TC1 fifo_overtime_interrupt = 0 sau reset");

    // =======================================================================
    // TC2: Push 4 byte -> reg32 day -> tu dong flush vao FIFO RAM
    //      cpu_read -> kiem tra data + length = 4
    // =======================================================================
    $display("\n===== TC2: Push 4 byte - flush vao FIFO RAM - cpu_read =====");
    do_reset;

    push_byte(8'hAA);
    push_byte(8'hBB);
    push_byte(8'hCC);
    push_byte(8'hDD);
    wait_clk(3);   // cho reg32_flush dien ra

    check(fifo_total_count == 5'd4, "TC2 fifo_total_count = 4 sau 4 byte");

    do_cpu_read;
    wait_clk(2);

    check(cpu_data_length_out === 3'd4,              "TC2 cpu_data_length_out = 4");
    check(cpu_data_out === 32'hDDCCBBAA,             "TC2 cpu_data_out = 0xDDCCBBAA");
    check(fifo_total_count    == 5'd0,               "TC2 fifo_total_count = 0 sau read");

    // =======================================================================
    // TC3: Push 1 byte -> overtime flush -> cpu_read -> length = 1
    // =======================================================================
    $display("\n===== TC3: Reg32 overtime flush (1 byte) =====");
    do_reset;

    push_byte(8'h42);
    wait_clk(REG32_OVERTIME_TIMEOUT + 4);  // cho overtime counter chay het

    check(mon_reg32_ot_int === 1'b1, "TC3 reg32_overtime_interrupt = 1");
    wait_clk(4);   // cho flush + pointer update hoan tat
    // fifo_total_count = (fifo_word_count << 2) + reg32_byte_count = 1*4 + 0 = 4
    check(fifo_total_count == 5'd4,  "TC3 fifo_total_count = 4 sau overtime flush (1 word)");

    do_cpu_read;
    wait_clk(2);
    check(cpu_data_length_out === 3'd1, "TC3 cpu_data_length_out = 1");
    check(cpu_data_out[7:0]   === 8'h42, "TC3 cpu_data_out[7:0] = 0x42");

    // =======================================================================
    // TC4: Push 2 byte -> overtime flush -> cpu_read -> length = 2
    // =======================================================================
    $display("\n===== TC4: Reg32 overtime flush (2 byte) =====");
    do_reset;

    push_byte(8'h11);
    push_byte(8'h22);
    wait_clk(REG32_OVERTIME_TIMEOUT + 4);

    check(mon_reg32_ot_int === 1'b1, "TC4 reg32_overtime_interrupt = 1");
    wait_clk(4);
    // fifo_total_count = (fifo_word_count << 2) + reg32_byte_count = 1*4 + 0 = 4
    check(fifo_total_count == 5'd4,  "TC4 fifo_total_count = 4 sau overtime flush (1 word)");

    do_cpu_read;
    wait_clk(2);
    check(cpu_data_length_out === 3'd2,    "TC4 cpu_data_length_out = 2");
    check(cpu_data_out[15:0]  === 16'h2211, "TC4 cpu_data_out[15:0] = 0x2211");

    // =======================================================================
    // TC5: Threshold interrupt
    //      FIFO_THRESHOLD = 8 bytes = 2 words
    //      Push 8 byte (2 full words) -> threshold_interrupt phai len
    // =======================================================================
    $display("\n===== TC5: Threshold interrupt (>= 8 bytes trong FIFO RAM) =====");
    do_reset;

    // Word 1: 4 byte
    push_byte(8'h01); push_byte(8'h02);
    push_byte(8'h03); push_byte(8'h04);
    wait_clk(3);   // flush word 1

    // Word 2: 4 byte
    push_byte(8'h05); push_byte(8'h06);
    push_byte(8'h07); push_byte(8'h08);
    wait_clk(3);   // flush word 2

    check(mon_threshold_int === 1'b1, "TC5 threshold_interrupt = 1 khi fifo >= THRESHOLD");

    // =======================================================================
    // TC6: FIFO overtime interrupt
    //      Push 1 word (4 byte) vao FIFO RAM, khong doc,
    //      sau fifo_overtime_timeout cycle fifo_overtime_interrupt phai len
    // =======================================================================
    $display("\n===== TC6: FIFO overtime interrupt =====");
    do_reset;

    push_byte(8'hAB); push_byte(8'hCD);
    push_byte(8'hEF); push_byte(8'h12);
    wait_clk(3);   // flush vao FIFO RAM (1 word, duoi threshold)

    // Doi overtime counter
    wait_clk(FIFO_OVERTIME_TIMEOUT + 4);
    check(mon_fifo_ot_int === 1'b1, "TC6 fifo_overtime_interrupt = 1 sau timeout");

    // =======================================================================
    // TC7: fifo_total_count chinh xac qua cac giai doan
    // =======================================================================
    $display("\n===== TC7: fifo_total_count chinh xac =====");
    do_reset;

    check(fifo_total_count == 5'd0, "TC7 ban dau = 0");

    push_byte(8'hAA);
    wait_clk(1);
    check(fifo_total_count == 5'd1, "TC7 sau 1 byte = 1");

    push_byte(8'hBB);
    wait_clk(1);
    check(fifo_total_count == 5'd2, "TC7 sau 2 byte = 2");

    push_byte(8'hCC);
    push_byte(8'hDD);
    wait_clk(3);   // reg32 day -> flush -> 1 word trong FIFO RAM
    check(fifo_total_count == 5'd4, "TC7 sau 4 byte (1 word flush) = 4");

    // Sau cpu_read: giam 4
    do_cpu_read;
    wait_clk(2);
    check(fifo_total_count == 5'd0, "TC7 sau cpu_read = 0");

    // =======================================================================
    // TC8: CPU read khi FIFO RAM rong -> khong co data moi
    // =======================================================================
    $display("\n===== TC8: cpu_read khi FIFO rong - khong thay doi output =====");
    do_reset;

    // Lay gia tri output hien tai lam baseline (sau reset la 0)
    wait_clk(2);
    do_cpu_read;          // FIFO rong, do_cpu_read = 0 -> output khong doi
    wait_clk(2);

    // length_out phai van la 0 (khong co write nao xay ra)
    check(cpu_data_length_out === 3'd0, "TC8 cpu_data_length_out giu nguyen khi FIFO rong");

    // =======================================================================
    // TC9: Push 3 byte (overtime) -> cpu_read tra dung gia tri + length = 3
    // =======================================================================
    $display("\n===== TC9: Overtime flush 3 byte -> cpu_read =====");
    do_reset;

    push_byte(8'hDE);
    push_byte(8'hAD);
    push_byte(8'hBE);
    wait_clk(REG32_OVERTIME_TIMEOUT + 4);

    check(mon_reg32_ot_int === 1'b1, "TC9 reg32_overtime_interrupt = 1");
    wait_clk(2);

    do_cpu_read;
    wait_clk(2);
    check(cpu_data_length_out === 3'd3,         "TC9 cpu_data_length_out = 3");
    check(cpu_data_out[23:0]  === 24'hBEADDE,   "TC9 cpu_data_out[23:0] = 0xBEADDE");

    // =======================================================================
    // TC10: Overtime counter reset khi co byte moi den giua chung
    //       Push 1 byte, doi gan timeout, push them -> counter phai reset
    //       -> khong co overtime interrupt
    // =======================================================================
    $display("\n===== TC10: Reg32 overtime counter reset khi co byte moi =====");
    do_reset;
    clear_mon;

    push_byte(8'h55);
    wait_clk(REG32_OVERTIME_TIMEOUT - 3);   // dung truoc timeout

    push_byte(8'hAA);                        // reset counter
    wait_clk(REG32_OVERTIME_TIMEOUT - 3);   // doi them gan timeout lan 2

    // Chua overtime (counter da reset tu byte thu 2)
    check(mon_reg32_ot_int === 1'b0, "TC10 overtime chua xay ra khi co byte moi giua chung");

    // Cho het lan 2
    wait_clk(6);
    check(mon_reg32_ot_int === 1'b1, "TC10 overtime xay ra sau khi khong con byte moi");

    // =======================================================================
    // TC11: Simultaneous flush + cpu_read (do_cpu_read va reg32_flush cung clk)
    //       FIFO duoc giu o 1 word -> fifo_word_count phai on dinh
    // =======================================================================
    $display("\n===== TC11: Dong thoi reg32_flush va cpu_read =====");
    do_reset;

    // Nap 4 byte -> flush 1 word vao FIFO RAM
    push_byte(8'h10); push_byte(8'h20);
    push_byte(8'h30); push_byte(8'h40);
    wait_clk(3);
    check(fifo_total_count == 5'd4, "TC11 truoc: fifo_total_count = 4");

    // Chuan bi thêm 4 byte de co reg32_flush dien ra dung luc cpu_read
    push_byte(8'h50); push_byte(8'h60);
    push_byte(8'h70); push_byte(8'h80);

    // cpu_read ngay khi reg32 vua day (flush se dien ra cung clk)
    @(posedge clk); #1;
    cpu_read = 1'b1;
    @(posedge clk); #1;
    cpu_read = 1'b0;
    wait_clk(3);

    // Sau do: 1 word da bi doc ra, 1 word moi vua flush vao -> tong van la 4
    check(fifo_total_count == 5'd4, "TC11 sau dong thoi flush+read: fifo_total_count = 4");

    // =======================================================================
    // TC12: Reset giua qua trinh -> trang thai sach
    // =======================================================================
    $display("\n===== TC12: Reset giua qua trinh =====");

    // Push 2 byte nhung chua flush
    push_byte(8'hFF);
    push_byte(8'hEE);
    wait_clk(1);

    // Reset dot ngot
    rst_n = 1'b0;
    repeat(3) @(posedge clk);
    #1;
    rst_n = 1'b1;
    @(posedge clk); #1;
    clear_mon;
    wait_clk(2);

    check(fifo_total_count == 5'd0,            "TC12 fifo_total_count = 0 sau reset");
    check(threshold_interrupt      === 1'b0,   "TC12 threshold_interrupt = 0 sau reset");
    check(reg32_overtime_interrupt === 1'b0,   "TC12 reg32_overtime_interrupt = 0 sau reset");
    check(fifo_overtime_interrupt  === 1'b0,   "TC12 fifo_overtime_interrupt = 0 sau reset");

    // Recover: push 4 byte hop le sau reset
    push_byte(8'h12); push_byte(8'h34);
    push_byte(8'h56); push_byte(8'h78);
    wait_clk(3);
    do_cpu_read;
    wait_clk(2);
    check(cpu_data_length_out === 3'd4,         "TC12 recover: length = 4");
    check(cpu_data_out        === 32'h78563412, "TC12 recover: data = 0x78563412");

    // =======================================================================
    // SUMMARY
    // =======================================================================
    wait_clk(4);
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