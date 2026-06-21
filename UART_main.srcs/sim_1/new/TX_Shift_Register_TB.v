`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/08/2026 10:11:52 PM
// Design Name: 
// Module Name: TX_Shift_Register_TB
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

module TX_Shift_Register_TB;

reg        clk;
reg        baud16_en;
reg        rst_n;
reg  [7:0] fifo_data;
reg        fifo_valid;
reg        parity_en;
reg        parity_type;
reg  [1:0] stop_bits;
wire       sr_read;
wire       txd;
wire       tx_busy;

TX_Shift_Register #(
    .DATA_BITS(8)
) dut (
    .clk        (clk),
    .baud16_en  (baud16_en),
    .rst_n      (rst_n),
    .fifo_data  (fifo_data),
    .fifo_valid (fifo_valid),
    .parity_en  (parity_en),
    .parity_type(parity_type),
    .stop_bits  (stop_bits),
    .sr_read    (sr_read),
    .txd        (txd),
    .tx_busy    (tx_busy)
);

initial clk = 0;
always #10 clk = ~clk;

parameter CLK_FREQ = 50_000_000;
parameter DIV_9600 = CLK_FREQ / (9600 * 16);  // = 325

// ===========================================================================
// BAUD16 GENERATOR - 9600 baud
// ===========================================================================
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
// Tinh parity (0 = even, 1 = odd)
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

// ---------------------------------------------------------------------------
// Task: wait N baud16 ticks
// ---------------------------------------------------------------------------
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

// ---------------------------------------------------------------------------
// Task: Nap 1 byte du lieu tu Sending_FIFO, cho sr_read 
// ---------------------------------------------------------------------------
task load_fifo_data;
    input [7:0] data;
    input       p_en;
    input       p_type;
    input [1:0] s_bits;

    begin
        parity_en   = p_en;
        parity_type = p_type;
        stop_bits   = s_bits;
        
        fifo_data   = data;
        fifo_valid  = 1'b1;

        $display("--- LOAD DATA = 0x%02h ---", data);

        while (sr_read != 1'b1) @(posedge clk);
        @(posedge clk); fifo_valid = 1'b0;

        if (sr_read != 1'b1) begin
            $display("[PASS] sr_read = 1 dung 1 clk sau khi nhan du lieu");
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] sr_read khong dung 1 clk sau khi nhan du lieu");
            fail_count = fail_count + 1;
        end
    end
endtask

// ---------------------------------------------------------------------------
// Task: Kiem tra frame sau khi gui du lieu
// ---------------------------------------------------------------------------
task check_tx_frame;
    input [7:0] data;
    input       exp_en;
    input       exp_type;
    input [1:0] exp_bits;

    integer t;
    reg     start_ok, data_ok, parity_ok, stop_ok;
    reg     par_bit;
    reg [7:0] received;

    begin
        $display("--- Kiem tra DATA 0x%02h ---", data);
        
        start_ok  = 1'b0;
        data_ok   = 1'b0;
        parity_ok = 1'b0;
        stop_ok   = 1'b0;
        received  = 8'd0;

        while (txd != 1'b0) @(posedge clk);
        wait_ticks(8);
        if (txd == 1'b0) begin
            start_ok = 1'b1;
        end

        for (t = 0; t < 8; t = t + 1) begin
            wait_ticks(16);
            received[t] = txd;
        end
        if (received === data) data_ok = 1'b1;
 
        if (exp_en) begin
            wait_ticks(16);
            par_bit = calc_parity(data, exp_type);
            if (txd == par_bit) parity_ok = 1'b1;
        end
 
        if (exp_bits == 2'b10) begin
            wait_ticks(16);
            if (txd == 1'b1) begin
                wait_ticks(16);
                if (txd == 1'b1) stop_ok = 1'b1;
            end 
        end
        else if (exp_bits == 2'b01) begin
            wait_ticks(16);
            if (txd == 1'b1) stop_ok = 1'b1;
        end
        wait_ticks(8);

        if (start_ok) begin
            $display("[PASS] 0x%02h start bit dung", data);
            pass_count = pass_count + 1;
        end 
        else begin
            $display("[FAIL] 0x%02h start bit sai", data);
            fail_count = fail_count + 1;
        end
 
        if (data_ok) begin
            $display("[PASS] 0x%02h data bits dung", data);
            pass_count = pass_count + 1;
        end 
        else begin
            $display("[FAIL] 0x%02h data bits sai", data);
            fail_count = fail_count + 1;
        end
 
        if (exp_en) begin
            if (parity_ok) begin
                $display("[PASS] 0x%02h parity bit dung", data);
                pass_count = pass_count + 1;
            end 
            else begin
                $display("[FAIL] 0x%02h parity bit sai", data);
                fail_count = fail_count + 1;
            end
        end
 
        if (stop_ok) begin
            $display("[PASS] 0x%02h stop bit dung", data);
            pass_count = pass_count + 1;
        end 
        else begin
            $display("[FAIL] 0x%02h stop bit sai", data);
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
        #1;
        $display("Time check tx busy %0d", $time);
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
// MAIN TEST
// ===========================================================================
initial begin
    $dumpfile("TX_Shift_Register_TB.vcd");
    $dumpvars(0, TX_Shift_Register_TB);

    rst_n      = 0;
    fifo_data  = 8'd0;
    fifo_valid = 1'b0;
    parity_en  = 1'b0;
    parity_type= 1'b0;
    stop_bits  = 2'b01;
    pass_count = 0;
    fail_count = 0;

    @(posedge clk); #1;
    rst_n = 1'b1;

    // =============================================================================================
    // TC1 - No parity, 1 stop bit: 4 byte dac trung (0x55, 0xAA, 0x00, 0xFF)
    // =============================================================================================
    $display("\n=== TC1: No parity, 1 stop, 4 byte (0x55/0xAA/0x00/0xFF) ===\n");

    load_fifo_data(8'h55, 1'b0, 1'b0, 2'b01);
    check_tx_frame(8'h55, 1'b0, 1'b0, 2'b01);
    
    load_fifo_data(8'hAA, 1'b0, 1'b0, 2'b01);
    check_tx_frame(8'hAA, 1'b0, 1'b0, 2'b01);

    load_fifo_data(8'h00, 1'b0, 1'b0, 2'b01);
    check_tx_frame(8'h00, 1'b0, 1'b0, 2'b01);

    load_fifo_data(8'hff, 1'b0, 1'b0, 2'b01);
    check_tx_frame(8'hff, 1'b0, 1'b0, 2'b01);

    // ===========================================================================
    // TC2 - Parity even, 2 stop bit
    // ===========================================================================
    $display("\n=== TC2: Parity even, 2 stop bit ===\n");
 
    load_fifo_data(8'hA5, 1'b1, 1'b0, 2'b10);
    check_tx_frame(8'hA5, 1'b1, 1'b0, 2'b10);
 
    load_fifo_data(8'h3C, 1'b1, 1'b0, 2'b10);
    check_tx_frame(8'h3C, 1'b1, 1'b0, 2'b10);

    // ===========================================================================
    // TC3: Parity odd, 1 stop bit
    // ===========================================================================
    $display("\n=== TC3: Parity odd, 1 stop bit ===\n");
 
    load_fifo_data(8'h81, 1'b1, 1'b1, 2'b01);
    check_tx_frame(8'h81, 1'b1, 1'b1, 2'b01);
 
    load_fifo_data(8'h7E, 1'b1, 1'b1, 2'b01);
    check_tx_frame(8'h7E, 1'b1, 1'b1, 2'b01);
 
    // ===========================================================================
    // TC4: Reset giua frame
    // ===========================================================================
    $display("\n=== TC4: Reset giua frame ===\n");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;
 
    wait_ticks(16);
    load_fifo_data(8'h86, 1'b0, 1'b0, 2'b01);
    @(posedge clk);
    while (txd != 1'b0) @(posedge clk);
    wait_ticks(16 * 5);

    rst_n = 1'b0;
    repeat(10) @(posedge clk); #1;
    rst_n = 1'b1;

    check_txd_and_tx_busy(1, 0);
    if (sr_read != 1'b0) $display("Sau rst_n sr_read = %0d sai logic", sr_read);
    else $display("Sau rst_n sr_read = %0d dung logic", sr_read);

    // ===========================================================================
    // TC5: Gui 2 byte du lieu lien tuc, Parity odd, 2 stop bit
    // ===========================================================================
    $display("\n=== TC5: Gui 2 byte du lieu lien tuc, Parity odd, 2 stop bit ===\n");
 
    load_fifo_data(8'h56, 1'b1, 1'b1, 2'b10);
    fork
        load_fifo_data(8'hF3, 1'b1, 1'b1, 2'b10);
        check_tx_frame(8'h56, 1'b1, 1'b1, 2'b10);
    join
    check_tx_frame(8'hF3, 1'b1, 1'b1, 2'b10);
    
    check_txd_and_tx_busy(1, 0);
  
    // =============================================================================================
    // SUMMARY
    // =============================================================================================
    wait_ticks(16);
    $display("\n====================================================");
    $display("  SIMULATION SUMMARY");
    $display("  PASS : %0d", pass_count);
    $display("  FAIL : %0d", fail_count);
    $display("  TOTAL: %0d", pass_count + fail_count);
    if (fail_count == 0)
        $display("  RESULT: ALL TESTS PASSED");
    else
        $display("  RESULT: %0d TEST(S) FAILED - check waveform", fail_count);
    $display("===================================================");
    $finish;
end

endmodule