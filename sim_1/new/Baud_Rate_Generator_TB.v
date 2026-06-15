`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/04/2026 12:16:37 AM
// Design Name: 
// Module Name: Baud_Rate_Generator_TB
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 = File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/04/2026 12:16:37 AM
// Design Name: 
// Module Name: Baud_Rate_Generator_TB
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 = File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module Baud_Rate_Generator_TB;

parameter CLK_FREQ      = 50_000_000;
parameter NUM_CHANNELS  = 16;
parameter CHANNEL_WIDTH = 4;

parameter DIV_2400   = CLK_FREQ / (2400   * 16);  // 1302
parameter DIV_9600   = CLK_FREQ / (9600   * 16);  // 325
parameter DIV_19200  = CLK_FREQ / (19200  * 16);  // 162
parameter DIV_38400  = CLK_FREQ / (38400  * 16);  // 81
parameter DIV_115200 = CLK_FREQ / (115200 * 16);  // 27

parameter TOLERANCE  = 1; 

reg                      clk;
reg                      rst_n;
reg                      cpu_baud_write;
reg  [2:0]               cpu_baud_select;
reg  [CHANNEL_WIDTH-1:0] cpu_baud_channel;
wire [NUM_CHANNELS-1:0]  baud16_en;

integer pass_count;
integer fail_count;

Baud_Rate_Generator #(
    .CLK_FREQ     (CLK_FREQ),
    .NUM_CHANNELS (NUM_CHANNELS),
    .CHANNEL_WIDTH(CHANNEL_WIDTH)
) dut (
    .clk             (clk),
    .rst_n           (rst_n),
    .cpu_baud_write  (cpu_baud_write),
    .cpu_baud_select (cpu_baud_select),
    .cpu_baud_channel(cpu_baud_channel),
    .baud16_en       (baud16_en)
);

initial clk = 0;
always #10 clk = ~clk;

initial begin
    $dumpfile("Baud_Rate_Generator_TB.vcd");
    $dumpvars(1, Baud_Rate_Generator_TB);
end

// ============================================================
// TASK: reset DUT ve trang thai mac dinh
// ============================================================
task do_reset;
    begin
        rst_n            = 1'b0;
        cpu_baud_write   = 1'b0;
        cpu_baud_select  = 3'd0;
        cpu_baud_channel = 4'd0;
        repeat(4) @(posedge clk); #1;
        rst_n = 1'b1;
        @(posedge clk); #1;
    end
endtask

// ============================================================
// TASK: ghi baud rate cho 1 kenh (pulse 1 cycle)
// ============================================================
task write_baud;
    input [3:0] ch;
    input [2:0] sel;
    begin
        @(posedge clk); #1;
        cpu_baud_write   = 1'b1;
        cpu_baud_channel = ch;
        cpu_baud_select  = sel;
        @(posedge clk); #1;
        cpu_baud_write   = 1'b0;
    end
endtask

// ============================================================
// TASK: do chu ky xung cua 1 kenh
// ============================================================
task measure_period;
    input  [3:0]   channel;
    output integer avg_period; 

    integer cycle_cnt;
    integer first_pulse_found;
    begin
        cycle_cnt           = 0;
        first_pulse_found   = 0;
        avg_period          = 0;

        while (cycle_cnt < DIV_2400 * 2 && first_pulse_found == 0) begin
            @(posedge clk);
            cycle_cnt = cycle_cnt + 1;
            if (baud16_en[channel] == 1'b1)
                first_pulse_found = 1;
        end

        if (first_pulse_found == 1) begin
            cycle_cnt = 0;
            @(posedge clk);
            cycle_cnt = cycle_cnt + 1;
            while (baud16_en[channel] == 1'b0 && cycle_cnt < DIV_2400 * 2) begin
                @(posedge clk);
                cycle_cnt = cycle_cnt + 1;
            end
            if (baud16_en[channel] == 1'b1)
                avg_period = cycle_cnt;
        end
    end
endtask

// ============================================================
// TASK: do period va in PASS/FAIL
// ============================================================
task verify_period;
    input [3:0]   channel;
    input integer expected_div;
    input [48:0] baud_label;

    integer measured;
    integer difference;
    begin
        measure_period(channel, measured);

        if (measured == 0) begin
            $display("[FAIL] CH%02d  BAUD = %-6s : TIMEOUT = khong phat hien xung", channel, baud_label);
            fail_count = fail_count + 1;
        end else begin
            difference = (measured > expected_div) ? (measured - expected_div)
                                            : (expected_div - measured);
            if (difference <= TOLERANCE) begin
                $display("[PASS] CH%02d  BAUD = %-6s : period = %4d (expected = %4d)",
                    channel, baud_label, measured, expected_div);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] CH%02d  BAUD = %-6s : period = %4d (expected = %4d)",
                    channel, baud_label, measured, expected_div);
                fail_count = fail_count + 1;
            end
        end
    end
endtask

// ============================================================
// TASK: kiem tra pulse width = 1 cycle
// ============================================================
task check_pulse_width;
    input [3:0]   channel;

    integer cycle_cnt;
    integer found;
    begin
        cycle_cnt = 0;
        found     = 0;

        while (cycle_cnt < DIV_2400 * 2 && found == 0) begin
            @(posedge clk);
            cycle_cnt = cycle_cnt + 1;
            if (baud16_en[channel] == 1'b1) begin
                found = 1;
                @(posedge clk);
                if (baud16_en[channel] == 1'b0) begin
                    $display("[PASS] CH%02d  pulse width = 1 cycle", channel);
                    pass_count = pass_count + 1;
                end else begin
                    $display("[FAIL] CH%02d  pulse width > 1 cycle (expected 1)", channel);
                    fail_count = fail_count + 1;
                end
            end
        end

        if (found == 0) begin
            $display("[FAIL] CH%02d : TIMEOUT = khong phat hien xung", channel);
            fail_count = fail_count + 1;
        end
    end
endtask

initial begin
    pass_count = 0;
    fail_count = 0;

    $display("========================================================");
    $display("  TESTBENCH: Baud_Rate_Generator");
    $display("========================================================");

    // ==========================================================
    // TC1: Reset va trang thai mac dinh
    // ==========================================================
    $display("\n=== TC1: Reset and Default 9600 (16 kenh) ===");
    do_reset;
    
    write_baud(4'd0, 3'd0);
    write_baud(4'd1, 3'd1);
    write_baud(4'd2, 3'd2);
    write_baud(4'd3, 3'd3);
    write_baud(4'd4, 3'd4);

    check_pulse_width(4'd15);
    verify_period(4'd15, DIV_9600, "9600");
    

    // ==========================================================
    // TC2: Ghi 5 baud len tung tren kenh 
    // ==========================================================
    $display("\n=== TC2: 5 Baud Rates ===");
    
    write_baud(4'd14, 3'd0);
    write_baud(4'd13, 3'd1);
    write_baud(4'd12, 3'd2);
    write_baud(4'd11, 3'd3);
    write_baud(4'd10, 3'd4);

    check_pulse_width(4'd14);
    check_pulse_width(4'd13);
    check_pulse_width(4'd12);
    check_pulse_width(4'd11);
    check_pulse_width(4'd10);

    verify_period(4'd14, DIV_2400,   "2400  ");
    verify_period(4'd13, DIV_9600,   "9600  ");
    verify_period(4'd12, DIV_19200,  "19200 ");
    verify_period(4'd11, DIV_38400,  "38400 ");
    verify_period(4'd10, DIV_115200, "115200");

    // ==========================================================
    // TC3: Ghi de lien tiep 
    // ==========================================================
    $display("\n=== TC3: Ghi de lien tiep ===");
    do_reset;
    
    write_baud(4'd9, 3'd0);
    write_baud(4'd9, 3'd2);
    write_baud(4'd9, 3'd4);

    write_baud(4'd8, 3'd1);
    write_baud(4'd8, 3'd2);

    check_pulse_width(4'd9);
    check_pulse_width(4'd8);

    verify_period(4'd9, DIV_115200, "115200");
    verify_period(4'd8, DIV_19200,  "19200 ");

    // ============================================================
    // SUMMARY
    // ============================================================
    $display("\n========================================================");
    $display("  SUMMARY");
    $display("  PASS : %0d", pass_count);
    $display("  FAIL : %0d", fail_count);
    $display("  TOTAL: %0d", pass_count + fail_count);
    if (fail_count == 0) $display("  RESULT: ALL TESTS PASSED !!!");
    else $display("  RESULT: %0d TEST(S) FAILED", fail_count);
    $display("========================================================");

    $finish;
end

endmodule
