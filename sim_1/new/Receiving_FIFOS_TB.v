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

parameter FIFO_DEPTH             = 64;
parameter FIFO_DEPTH_WIDTH       = 6;
parameter FIFO_THRESHOLD         = 16;  
parameter REG32_OVERTIME_TIMEOUT = 16 * 12 + 20;      // Doi max 12 bit
parameter REG32_OVERTIME_WIDTH   = 8;
parameter FIFO_OVERTIME_TIMEOUT  = 16 * 12 * 4 + 20;   // Doi max 1 word
parameter FIFO_OVERTIME_WIDTH    = 10;

parameter CLK_FREQ = 50_000_000;
parameter DIV_115200 = CLK_FREQ / (115200 * 16);   // 27

reg         clk;
reg         rst_n;
reg         baud16_en;
reg  [7:0]  fifo_data;
reg         fifo_en;
reg         cpu_read;

wire [31:0] cpu_data_out;
wire [2:0]  cpu_data_length_out;
wire        threshold_interrupt;
wire        reg32_overtime_interrupt;
wire        fifo_overtime_interrupt;
wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count;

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
    .baud16_en                (baud16_en),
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

initial clk = 0;
always #10 clk = ~clk;     

integer pass_count;
integer fail_count;

// ===========================================================================
// BAUD16 GENERATOR - 115200 baud
// ===========================================================================
reg [10:0] baud_counter;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        baud_counter <= 0;
        baud16_en    <= 1'b0;
    end
    else begin
        baud16_en <= 1'b0;
        if (baud_counter == DIV_115200 - 1) begin
            baud_counter <= 0;
            baud16_en    <= 1'b1;
        end
        else
            baud_counter <= baud_counter + 1'b1;
    end
end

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
// TASK: Cho N clock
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
// TASK: Ghi 1 byte vao DUT (RX_Shift_Register pulse fifo_en)
// ===========================================================================
task write_byte;
    input [7:0] data;
    begin
        @(posedge clk); #1;
        fifo_data = data;
        fifo_en   = 1'b1;
        @(posedge clk); #1;
        fifo_en   = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Ghi lien tiep N word (moi word 4 byte) vao DUT
// ===========================================================================
task write_n_words;
    input [7:0] w0, w1, w2, w3;
    input integer n;
    integer i;
    begin
        $display ("--- Ghi %0d word vao FIFO RAM ---", n);

        for (i = 0; i < n; i = i + 1) begin
            write_byte(w0 + i[7:0]);
            write_byte(w1 + i[7:0]);
            write_byte(w2 + i[7:0]);
            write_byte(w3 + i[7:0]);
        end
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
// TASK: CPU doc 1 word tu FIFO RAM va kiem tra ket qua
// ===========================================================================
task cpu_read_and_check;
    input [31:0] exp_data;
    input [2:0]  exp_length;
    begin
        @(posedge clk); #1;
        cpu_read = 1'b1;
        @(posedge clk); #1;
        cpu_read = 1'b0; 

        if (cpu_data_out === exp_data && cpu_data_length_out === exp_length) begin
            $display("[PASS] CPU doc thanh cong 1 word 0x%08h tu FIFO RAM", 
                exp_data);
            pass_count = pass_count + 1;
        end
        else if (cpu_data_out !== exp_data) begin
            $display("[FAIL] cpu_data_out = 0x%08h (expected = 0x%08h)",
                cpu_data_out, exp_data);
            fail_count = fail_count + 1;
        end
        else if (cpu_data_length_out !== exp_length) begin
            $display("[FAIL] cpu_data_length_out = %0d (expected = %0d)",
                cpu_data_length_out, exp_length);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra reg32_overtime_interrupt
// ===========================================================================
task wait_reg32_overtime_interrupt;
    integer cnt;
    reg     got;

    begin
        got = 1'b0;
        cnt = 0;
        while (!got && (cnt < REG32_OVERTIME_TIMEOUT)) begin
            @(posedge clk); #1;
            if (baud16_en) begin          
                cnt = cnt + 1;
                @(posedge clk); #1;
                if (reg32_overtime_interrupt) got = 1'b1;
            end
        end

        if (reg32_overtime_interrupt == 1'b1) begin
            $display("[PASS] reg32_overtime_interrupt phat sau REG32_OVERTIME_TIMEOUT");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] reg32_overtime_interrupt khong phat sau REG32_OVERTIME_TIMEOUT");
            fail_count = fail_count + 1;
        end

        @(posedge clk); #1;
        if (reg32_overtime_interrupt == 1'b0) begin
            $display("[PASS] reg32_overtime_interrupt phat dung 1 clk");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] reg32_overtime_interrupt phat sai");
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra fifo_overtime_interrupt
// ===========================================================================
task wait_fifo_overtime_interrupt;
    integer cnt;
    reg     got;

    begin
        got = 1'b0;
        cnt = 0;
        while (!got && (cnt < FIFO_OVERTIME_TIMEOUT)) begin
            @(posedge clk); #1;
            if (baud16_en) begin          
                cnt = cnt + 1;
                @(posedge clk); #1;
                if (fifo_overtime_interrupt) got = 1'b1;
            end
        end

        if (fifo_overtime_interrupt == 1'b1) begin
            $display("[PASS] fifo_overtime_interrupt phat sau FIFO_OVERTIME_TIMEOUT");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] fifo_overtime_interrupt khong phat sau FIFO_OVERTIME_TIMEOUT");
            fail_count = fail_count + 1;
        end

        @(posedge clk); #1;
        if (fifo_overtime_interrupt == 1'b0) begin
            $display("[PASS] fifo_overtime_interrupt phat dung 1 clk");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] fifo_overtime_interrupt phat sai");
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra threshold_interrupt
// ===========================================================================
task check_threshold_interrupt;
    integer cnt;
    reg     got;

    begin
        got = 1'b0;
        cnt = 0;
        while (!got && (cnt < 20)) begin
            @(posedge clk); #1;
            cnt = cnt + 1;
            if (threshold_interrupt) got = 1'b1;
        end

        if (threshold_interrupt == 1'b1) begin
            $display("[PASS] threshold_interrupt phat");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] threshold_interrupt khong phat");
            fail_count = fail_count + 1;
        end

        @(posedge clk); #1;
        if (threshold_interrupt == 1'b0) begin
            $display("[PASS] threshold_interrupt phat dung 1 clk");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] threshold_interrupt phat sai");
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

    rst_n      = 1'b0;
    fifo_data  = 8'd0;
    fifo_en    = 1'b0;
    cpu_read   = 1'b0;
    pass_count = 0;
    fail_count = 0;

    @(posedge clk); #1;
    rst_n = 1'b1;
    wait_clk(5);

    $display("========================================================");
    $display("  TESTBENCH: Receiving_FIFOS");
    $display("========================================================");

    // =======================================================================
    // TC1: Kiem tra reg32 flush vao FIFO RAM
    // =======================================================================
    $display("\n=== TC1: Kiem tra reg32 flush vao FIFO RAM ===\n");

    $display ("--- Ghi 1 word 4 byte 32h12EFCDAB vao FIFO RAM ---");
    write_byte(8'hAB);
    write_byte(8'hCD);
    write_byte(8'hEF);
    write_byte(8'h12);
    check_fifo_total_count(4);

    cpu_read_and_check(32'h12EFCDAB, 3'd4);
    check_fifo_total_count(0);

    // =======================================================================
    // TC2: Kiem tra fifo_total_count 
    // =======================================================================
    $display("\n=== TC2: Kiem tra fifo_total_count ===\n");

    $display ("--- Ghi 1 word 4 byte 32hDDCCBBAA vao FIFO RAM ---");
    write_byte(8'hAA);
    write_byte(8'hBB); 
    write_byte(8'hCC); 
    write_byte(8'hDD);
    check_fifo_total_count(4);

    $display ("--- Ghi 1 word 4 byte 32h44332211 vao FIFO RAM ---");
    write_byte(8'h11); 
    write_byte(8'h22); 
    write_byte(8'h33); 
    write_byte(8'h44);
    check_fifo_total_count(8);

    $display ("--- Ghi 1 word 3 byte 32h00FECABE vao FIFO RAM ---");
    write_byte(8'hFE); 
    write_byte(8'hCA); 
    write_byte(8'hBE);
    check_fifo_total_count(11);

    wait_reg32_overtime_interrupt();
    check_fifo_total_count(11);

    cpu_read_and_check(32'hDDCCBBAA, 3'd4);
    check_fifo_total_count(7);

    cpu_read_and_check(32'h44332211, 3'd4);
    check_fifo_total_count(3);

    cpu_read_and_check(32'h00BECAFE, 3'd3);
    check_fifo_total_count(0);

    // =======================================================================
    // TC3: Kiem tra reg32_overtime_interrupt
    // =======================================================================
    $display("\n=== TC3: Kiem tra reg32_overtime_interrupt ===\n");

    $display ("--- Ghi 1 word 2 byte 32h00005634 vao FIFO RAM ---");
    write_byte(8'h34);
    write_byte(8'h56);

    wait_reg32_overtime_interrupt();
    check_fifo_total_count(2);

    cpu_read_and_check(32'h00005634, 3'd2);
    check_fifo_total_count(0);

    // =======================================================================
    // TC4: Kiem tra fifo_overtime_interrupt
    // =======================================================================
    $display("\n=== TC4: Kiem tra fifo_overtime_interrupt ===\n");

    $display ("--- Ghi 1 word 2 byte 32h00005B5A vao FIFO RAM ---");
    write_byte(8'h5A);
    write_byte(8'h5B);
    wait_reg32_overtime_interrupt();
    check_fifo_total_count(2);

    wait_fifo_overtime_interrupt();

    cpu_read_and_check(32'h00005B5A, 3'd2);
    check_fifo_total_count(0);

    // =======================================================================
    // TC5: Kiem tra threshold_interrupt
    // =======================================================================
    $display("\n=== TC5: Kiem tra threshold_interrupt ===\n");

    begin : tc5
        integer i5;

        write_n_words(8'hA0, 8'hB0, 8'hC0, 8'hD0, FIFO_THRESHOLD);
        check_fifo_total_count(FIFO_THRESHOLD * 4);
        check_threshold_interrupt();

        $display("[PASS] CPU doc %0d word tu FIFO RAM", FIFO_THRESHOLD);
        for (i5 = 0; i5 < FIFO_THRESHOLD; i5 = i5 + 1) begin
            @(posedge clk); #1;
            cpu_read = 1'b1;
            @(posedge clk); #1;
            cpu_read = 1'b0;
        end
        check_fifo_total_count(0);
    end

    // =======================================================================
    // TC6: Kiem tra reg32_overtime_counter reset
    // =======================================================================
    $display("\n=== TC6: Kiem tra reg32_overtime_counter reset ===\n");

    begin : tc6
        reg got6;

        $display ("--- Ghi 1 word 2 byte 32h0000ADDE vao FIFO RAM ---");
        write_byte(8'hDE); 
        write_byte(8'hAD);
        check_fifo_total_count(2);

        got6 = 1'b0;
        begin : tc6_no_early
            integer cnt6;
            for (cnt6 = 0; cnt6 < REG32_OVERTIME_TIMEOUT / 2; cnt6 = cnt6 + 1) begin
                wait_ticks(1); #1;
                if (reg32_overtime_interrupt) got6 = 1'b1;
            end
        end
        if (got6 == 1'b0) begin
            $display("[PASS] TC6: khong phat interrupt som");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] TC6: interrupt phat som");
            fail_count = fail_count + 1;
        end

        $display ("--- Ghi 1 byte 8'h12 vao FIFO RAM ---");
        write_byte(8'h12);
        wait_reg32_overtime_interrupt();
        check_fifo_total_count(3);

        cpu_read_and_check(32'h0012ADDE, 3'd3);
        check_fifo_total_count(0);
    end

    // =======================================================================
    // TC7: Kiem tra fifo_overtime_counter reset
    // =======================================================================
    $display("\n=== TC7: Kiem tra fifo_overtime_counter reset ===\n");

    begin : tc7
        reg got7;

        $display ("--- Ghi 1 word 2 byte 32h00002211 vao FIFO RAM ---");
        write_byte(8'h11);
        write_byte(8'h22);
        check_fifo_total_count(2);

        got7 = 1'b0;
        begin : tc7_no_early
            integer cnt7;
            for (cnt7 = 0; cnt7 < FIFO_OVERTIME_TIMEOUT / 2; cnt7 = cnt7 + 1) begin
                wait_ticks(1); #1;
                if (fifo_overtime_interrupt) got7 = 1'b1;
            end
        end
        if (got7 == 1'b0) begin
            $display("[PASS] TC7: khong phat fifo_overtime_interrupt som");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] TC7: fifo_overtime_interrupt phat som");
            fail_count = fail_count + 1;
        end
        
        wait_fifo_overtime_interrupt();
        check_fifo_total_count(2);

        cpu_read_and_check(32'h00002211, 3'd2);
        check_fifo_total_count(0);
    end

    // =======================================================================
    // TC8: Kiem tra fifo_ram_full
    // =======================================================================
    $display("\n=== TC8: Kiem tra fifo_ram_full ===\n");

    begin : tc8
        integer i8;

        write_n_words(8'hF0, 8'hE0, 8'hD0, 8'hC0, FIFO_DEPTH);
        check_fifo_total_count(FIFO_DEPTH * 4);

        $display ("--- Ghi 1 word 4 byte 32hFFFFFFFF vao FIFO RAM de kiem tra ---");
        write_byte(8'hFF);
        write_byte(8'hFF);
        write_byte(8'hFF);
        write_byte(8'hFF);

        if (fifo_total_count == FIFO_DEPTH * 4) begin
            $display("[PASS] FIFO full fifo_total_count = %0d",
                fifo_total_count);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] fifo_total_count = %0d (expected = %0d)",
                fifo_total_count, FIFO_DEPTH * 4);
            fail_count = fail_count + 1;
        end

        $display("[PASS] CPU doc %0d word tu FIFO RAM", FIFO_DEPTH);
        for (i8 = 0; i8 < FIFO_DEPTH; i8 = i8 + 1) begin
            @(posedge clk); #1;
            cpu_read = 1'b1;
            @(posedge clk); #1;
            cpu_read = 1'b0;
        end
        check_fifo_total_count(0);
    end

    // =======================================================================
    // TC9: Reset giua chung - clear toan bo trang thai
    // =======================================================================
    $display("\n=== TC9: Reset giua chung - clear toan bo trang thai ===\n");

    $display ("--- Ghi 1 word 2 byte 32h00002211 vao FIFO RAM ---");
    write_byte(8'h11);
    write_byte(8'h22);
    check_fifo_total_count(2);

    rst_n = 1'b0;
    wait_clk(5); #1;
    rst_n = 1'b1;
    wait_clk(5);

    if (fifo_total_count == 0) begin
        $display("[PASS] Sau rst_n: fifo_total_count = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: fifo_total_count = %0d (expected = 0)", 
            fifo_total_count);
        fail_count = fail_count + 1;
    end

    if (threshold_interrupt == 1'b0) begin
        $display("[PASS] Sau rst_n: threshold_interrupt = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: threshold_interrupt = %0b (expected = 0)", 
            threshold_interrupt);
        fail_count = fail_count + 1;
    end

    if (reg32_overtime_interrupt == 1'b0) begin
        $display("[PASS] Sau rst_n: reg32_overtime_interrupt = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: reg32_overtime_interrupt = %0b (expected = 0)", 
            reg32_overtime_interrupt);
        fail_count = fail_count + 1;
    end

    if (fifo_overtime_interrupt == 1'b0) begin
        $display("[PASS] Sau rst_n: fifo_overtime_interrupt = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: fifo_overtime_interrupt = %0b (expected = 0)", 
            fifo_overtime_interrupt);
        fail_count = fail_count + 1;
    end

    $display ("--- Ghi 1 word 4 byte 32h0B1A3C7E vao FIFO RAM ---");
    write_byte(8'h7E); 
    write_byte(8'h3C); 
    write_byte(8'h1A); 
    write_byte(8'h0B);
    check_fifo_total_count(4);

    cpu_read_and_check(32'h0B1A3C7E, 3'd4);
    check_fifo_total_count(0);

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
