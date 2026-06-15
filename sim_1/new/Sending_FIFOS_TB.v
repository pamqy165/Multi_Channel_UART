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
        @(posedge clk); #1;
        cpu_data_in     = data;
        cpu_data_length = length;
        cpu_write       = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Kiem tra byte gui qua TX_Shift_Register
// ===========================================================================
task read_and_check_byte_out;
    input [7:0] exp_data;
    input [FIFO_DEPTH_WIDTH:0] byte_idx;   

    begin
        while (fifo_valid != 1'b1 )  @(posedge clk);

        if (fifo_data === exp_data) begin
            $display("[PASS] Byte[%0d]: fifo_data = 0x%02h (expected = 0x%02h)",
                byte_idx, fifo_data, exp_data);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] Byte[%0d]: fifo_data = 0x%02h (expected = 0x%02h)",
                byte_idx, fifo_data, exp_data);
            fail_count = fail_count + 1;
        end

        @(posedge clk); sr_read = 1'b1;
        @(posedge clk); sr_read = 1'b0;
        
        if (fifo_valid == 1'b1) begin
            $display("[FAIL] Byte[%0d]: fifo_valid = %0b sau khi sr_read = 1", 
                byte_idx, fifo_valid);
            fail_count = fail_count + 1;
        end
        else begin
            $display("[PASS] Byte[%0d]: fifo_valid = %0b khi sr_read = 1", 
                byte_idx, fifo_valid);
            pass_count = pass_count + 1;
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

    // =======================================================================
    // TC1: Ghi 1 word 4 byte 
    // =======================================================================
    $display("\n=== TC1: Ghi 1 word 4 byte ===");

    cpu_write_word(32'hDEADBEEF, 3'd4);
    check_total_count(4); 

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
    $display("\n=== TC2: Ghi word 2 byte ===");

    cpu_write_word(32'h00001234, 3'd2);
    check_total_count(2);

    read_and_check_byte_out(8'h34, 0);
    read_and_check_byte_out(8'h12, 1);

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
    $display("\n=== TC3: Ghi 1 word 4 byte, 1 word 3 byte ===");

    cpu_write_word(32'hAABBCCDD, 3'd4);
    check_total_count(4);
    cpu_write_word(32'h00220044, 3'd3);
    check_total_count(7);
    cpu_write_word(32'h00ff36, 3'd2);
    check_total_count(9);

    read_and_check_byte_out(8'hDD, 0); 
    read_and_check_byte_out(8'hCC, 1);
    read_and_check_byte_out(8'hBB, 2); 
    read_and_check_byte_out(8'hAA, 3); 

    read_and_check_byte_out(8'h44, 4); 
    read_and_check_byte_out(8'h00, 5); 
    read_and_check_byte_out(8'h22, 6);

    read_and_check_byte_out(8'h36, 7); 
    read_and_check_byte_out(8'hff, 8);

    // =======================================================================
    // TC4: Reset giua chung
    // =======================================================================
    $display("\n=== TC4: Reset giua chung ===");

    cpu_write_word(32'h89ABCDEF, 3'd4);
    read_and_check_byte_out(8'hEF, 0);
    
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

    cpu_write_word(32'h0000007E, 3'd1);
    read_and_check_byte_out(8'h7E, 0);

    // =======================================================================
    // TC5: Kiem tra ngat threshold_interrupt
    // =======================================================================
    $display("\n=== TC5: Kiem tra ngat threshold_interrupt ===");

    begin : write_over_threshold
        integer i;
        for (i = 0; i < FIFO_THRESHOLD + 1; i = i + 1) begin
            cpu_write_word({24'h78AB00, i[7:0]}, 3'd4);
        end
        $display("fifo_word_count = %0d, FIFO_THRESHOLD = %0d", i, FIFO_THRESHOLD);
    end

    // Khi giam fifo_word_count = FIFO_THRESHOLD - 1, threshold_interrupt phai = 1
    read_and_check_byte_out(8'h00, 0);
    read_and_check_byte_out(8'h00, 1);
    read_and_check_byte_out(8'hAB, 2);
    read_and_check_byte_out(8'h78, 3);
    // threshold_interrupt chi phat dung 1 clk khi giam xuong duoi FIFO_THRESHOLD
    check_threshold_interrupt();

    begin : read_fifo
        integer h;
        for (h = 1; h < FIFO_THRESHOLD * 4 + 1; h = h + 1) begin
            while (fifo_valid != 1'b1)  @(posedge clk);

            @(posedge clk); sr_read = 1'b1;
            @(posedge clk); sr_read = 1'b0;
        end
    end

    // =======================================================================
    // TC6: FIFO full – ghi FIFO_DEPTH + 1 word
    // =======================================================================
    $display("\n=== TC6: Kiem tra FIFO full ===");

    begin : write_fifo_full
        integer j;
        for (j = 0; j < FIFO_DEPTH; j = j + 1) begin
            cpu_write_word({24'hCAFE00, j[7:0]}, 3'd4);
        end
        //Them word nay moi full
        //Boi vi khi write thi 1 word se duoc ghi vao reg32
        cpu_write_word(32'h12345678, 3'd4);
        //word tran 
        cpu_write_word(32'h0000ABCD, 3'd2);
        
        $display("fifo_word_count = %0d, FIFO_DEPTH = %0d", j + 2, FIFO_DEPTH);
    end

    begin : read_fifo_all
        integer k;
        integer timeout;
        for (k = 0; k < FIFO_DEPTH * 4 + 6; k = k + 1) begin
            timeout = 0;
            while ((fifo_valid != 1'b1) && (timeout < 10)) begin
                @(posedge clk);
                timeout = timeout + 1;
            end

            if (((k == FIFO_DEPTH * 4 + 4) || (k == FIFO_DEPTH * 4 + 5)) && (timeout >= 10)) begin
                $display("[PASS] word tran khong duoc ghi vao FIFO");
                pass_count = pass_count + 1;
            end
            else begin
                @(posedge clk); sr_read = 1'b1;
                @(posedge clk); sr_read = 1'b0;
            end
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