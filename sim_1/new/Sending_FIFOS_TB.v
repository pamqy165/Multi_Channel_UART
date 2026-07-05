`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/08/2026 10:11:52 PM
// Design Name: 
// Module Name: Sending_FIFOS_TB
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

module Sending_FIFOS_TB;

parameter FIFO_DEPTH        = 64;    
parameter FIFO_DEPTH_WIDTH  = 6;
parameter FIFO_THRESHOLD    = 16;

reg         clk;
reg         rst_n;
reg  [31:0] cpu_data_in;
reg  [2:0]  cpu_data_length;
reg         cpu_write;
reg         sr_read;

wire [7:0]  fifo_data;
wire        fifo_valid;
wire        threshold_interrupt;
wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count;

Sending_FIFOS #(
    .FIFO_DEPTH       (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD   (FIFO_THRESHOLD)
) dut (
    .clk                (clk),
    .rst_n              (rst_n),
    .cpu_data_in        (cpu_data_in),
    .cpu_data_length    (cpu_data_length),
    .cpu_write          (cpu_write),
    .sr_read            (sr_read),

    .fifo_data          (fifo_data),
    .fifo_valid         (fifo_valid),
    .threshold_interrupt(threshold_interrupt),
    .fifo_total_count   (fifo_total_count)
);

initial clk = 0;
always #10 clk = ~clk; 

integer pass_count;
integer fail_count;

// ===========================================================================
// TASK: CPU ghi 1 word vao FIFO
// ===========================================================================
task cpu_write_word;
    input [31:0] data;
    input [2:0]  length;
    begin
        $display ("--- CPU ghi 1 word 0x%08h vao FIFO RAM ---", data);

        @(posedge clk); #1;
        cpu_data_in     = data;
        cpu_data_length = length;
        cpu_write       = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Kiem tra fifo_total_count
// ===========================================================================
task check_fifo_total_count;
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
// TASK: Kiem tra byte gui qua TX_Shift_Register
// ===========================================================================
task read_and_check_byte_out;
    input [7:0] exp_data;
    input [FIFO_DEPTH_WIDTH:0] byte_idx;   
    reg data_ok, valid_ok;
    
    begin
        $display ("--- Doc 1 byte 0x%02h tu FIFO RAM ---", exp_data);

        while (fifo_valid != 1'b1 )  @(posedge clk);
        data_ok = (fifo_data === exp_data);

        @(posedge clk); sr_read = 1'b1;
        @(posedge clk); sr_read = 1'b0;

        valid_ok = (fifo_valid == 1'b0);

        if (data_ok && valid_ok) begin
            $display("[PASS] Byte[%0d]: 0x%02h doc dung va fifo_valid = 0 sau sr_read", 
                byte_idx, exp_data);
            pass_count = pass_count + 1;
        end
        else begin
            if (!data_ok)
                $display("[FAIL] Byte[%0d]: fifo_data = 0x%02h sai (expected = 0x%02h)",
                    byte_idx, fifo_data, exp_data);
            if (!valid_ok)
                $display("[FAIL] Byte[%0d]: fifo_valid = %0b sai sau khi sr_read = 1 (expected = 0)", 
                    byte_idx, fifo_valid);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra threshold_interrupt
// ===========================================================================
task check_threshold_interrupt;
    begin
        @(posedge clk); #1;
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
    $dumpfile("Sending_FIFOS_TB.vcd");
    $dumpvars(0, Sending_FIFOS_TB);

    rst_n           = 1'b0;
    cpu_data_in     = 32'd0;
    cpu_data_length = 3'd0;
    cpu_write       = 1'b0;
    sr_read         = 1'b0;
    pass_count      = 0;
    fail_count      = 0;

    @(posedge clk); #1;
    rst_n = 1'b1;

    $display("========================================================");
    $display("  TESTBENCH: Sending_FIFOS");
    $display("========================================================");

    // =======================================================================
    // TC1: Ghi 1 word 4 byte 
    // =======================================================================
    $display("\n=== TC1: Ghi 1 word 4 byte ===\n");

    cpu_write_word(32'hDEADBEEF, 3'd4);
    check_fifo_total_count(4); 

    read_and_check_byte_out(8'hEF, 0); 
    read_and_check_byte_out(8'hBE, 1);
    read_and_check_byte_out(8'hAD, 2);
    read_and_check_byte_out(8'hDE, 3);

    // Sau khi doc het: fifo_valid phai = 0
    if (fifo_valid == 1'b0) begin
        $display("[PASS] fifo_valid = 0 sau khi doc het");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] fifo_valid = %0b sau khi doc het (expected = 0)", fifo_valid);
        fail_count = fail_count + 1;
    end

    // =======================================================================
    // TC2: Ghi 1 word 2 byte
    // =======================================================================
    $display("\n=== TC2: Ghi word 2 byte ===\n");

    cpu_write_word(32'h00001234, 3'd2);
    check_fifo_total_count(2);

    read_and_check_byte_out(8'h34, 0);
    read_and_check_byte_out(8'h12, 1);
    check_fifo_total_count(0);

    if (fifo_valid == 1'b0) begin
        $display("[PASS] fifo_valid = 0 sau khi doc het 2 byte");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] fifo_valid = %0b sau khi doc het 2 byte", fifo_valid);
        fail_count = fail_count + 1;
    end

    // =======================================================================
    // TC3: Ghi 1 word 4 byte, 1 word 3 byte, 1 word 2 byte
    // =======================================================================
    $display("\n=== TC3: Ghi 1 word 4 byte, 1 word 3 byte ===\n");

    cpu_write_word(32'hAABBCCDD, 3'd4);
    check_fifo_total_count(4);
    cpu_write_word(32'h00220044, 3'd3);
    check_fifo_total_count(7);
    cpu_write_word(32'h00ff36, 3'd2);
    check_fifo_total_count(9);

    read_and_check_byte_out(8'hDD, 0); 
    read_and_check_byte_out(8'hCC, 1);
    read_and_check_byte_out(8'hBB, 2); 
    read_and_check_byte_out(8'hAA, 3); 
    check_fifo_total_count(5);

    read_and_check_byte_out(8'h44, 4); 
    read_and_check_byte_out(8'h00, 5); 
    read_and_check_byte_out(8'h22, 6);
    check_fifo_total_count(2);

    read_and_check_byte_out(8'h36, 7); 
    read_and_check_byte_out(8'hff, 8);
    check_fifo_total_count(0);

    // =======================================================================
    // TC4: Reset giua chung
    // =======================================================================
    $display("\n=== TC4: Reset giua chung ===\n");

    cpu_write_word(32'h89ABCDEF, 3'd4);
    read_and_check_byte_out(8'hEF, 0);
    check_fifo_total_count(3);
    
    rst_n = 1'b0;
    repeat(5) @(posedge clk); #1;
    rst_n = 1'b1;

    if (fifo_valid == 1'b0) begin
        $display("[PASS] Sau rst_n: fifo_valid = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: fifo_valid = %0b (expected = 0)", fifo_valid);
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

    check_fifo_total_count(0);
    cpu_write_word(32'h0000007E, 3'd1);
    check_fifo_total_count(1);
    read_and_check_byte_out(8'h7E, 0);
    check_fifo_total_count(0);

    // =======================================================================
    // TC5: Kiem tra threshold_interrupt
    // =======================================================================
    $display("\n=== TC5: Kiem tra threshold_interrupt ===\n");

    begin : write_over_threshold
        integer i;
        for (i = 0; i < FIFO_THRESHOLD + 1; i = i + 1) begin
            @(posedge clk); #1;
            cpu_data_in     = {24'h78AB00, i[7:0]};
            cpu_data_length = 3'd4;
            cpu_write       = 1'b1;
            @(posedge clk); #1;
            cpu_write = 1'b0;
        end
    end
    $display("--- CPU ghi %0d word vao FIFO RAM ---", FIFO_THRESHOLD + 1);
    check_fifo_total_count(17 * 4);

    read_and_check_byte_out(8'h00, 0);
    read_and_check_byte_out(8'h00, 1);
    read_and_check_byte_out(8'hAB, 2);
    read_and_check_byte_out(8'h78, 3);
    check_fifo_total_count(16 * 4);

    check_threshold_interrupt();

    $display ("--- Doc %0d byte tu FIFO RAM ---", fifo_total_count);
    begin : read_fifo
        integer h;
        for (h = 0; h < FIFO_THRESHOLD * 4; h = h + 1) begin
            while (fifo_valid != 1'b1)  @(posedge clk);

            @(posedge clk); sr_read = 1'b1;
            @(posedge clk); sr_read = 1'b0;
        end
    end
    check_fifo_total_count(0);

    // =======================================================================
    // TC6: FIFO full – ghi FIFO_DEPTH + 1 word
    // =======================================================================
    $display("\n=== TC6: Kiem tra FIFO full ===\n");

    begin : write_fifo_full
        integer j;
        for (j = 0; j < FIFO_DEPTH + 1; j = j + 1) begin // + 1 do load vao REGISTER
            @(posedge clk); #1;
            cpu_data_in     = {24'hCAFE00, j[7:0]};
            cpu_data_length = 3'd4;
            cpu_write       = 1'b1;
            @(posedge clk); #1;
            cpu_write = 1'b0;
        end
    end
    $display("--- CPU ghi %0d word vao FIFO RAM ---", FIFO_DEPTH + 1);
    check_fifo_total_count(65 * 4);

    cpu_write_word(32'h0000ABCD, 3'd2);
    check_fifo_total_count(65 * 4);

    $display ("--- Doc %0d byte tu FIFO RAM ---", fifo_total_count);
    begin : read_fifo_all
        integer k;
        for (k = 0; k < (FIFO_DEPTH + 1) * 4; k = k + 1) begin
            while (fifo_valid != 1'b1)  @(posedge clk);

            @(posedge clk); sr_read = 1'b1;
            @(posedge clk); sr_read = 1'b0;
        end
    end
    check_fifo_total_count(0);

    // =======================================================================
    // SUMMARY
    // =======================================================================
    repeat(10) @(posedge clk);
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