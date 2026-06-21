`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/08/2026 10:11:52 PM
// Design Name: 
// Module Name: RX_Shift_Register_TB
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

module RX_Shift_Register_TB;

parameter DATA_BITS = 8;
parameter CLK_FREQ  = 50_000_000;
parameter DIV_9600  = CLK_FREQ / (9600 * 16);  // 325

reg        clk;
reg        baud16_en;
reg        rst_n;
reg        rxd;
reg        parity_en;
reg        parity_type;
reg  [1:0] stop_bits;

wire [7:0] fifo_data;
wire       fifo_write;
wire       frame_err;
wire       parity_err;

RX_Shift_Register #(
    .DATA_BITS (DATA_BITS)
) dut (
    .clk         (clk),
    .baud16_en   (baud16_en),
    .rst_n       (rst_n),
    .rxd         (rxd),
    .parity_en   (parity_en),
    .parity_type (parity_type),
    .stop_bits   (stop_bits),

    .fifo_data   (fifo_data),
    .fifo_write  (fifo_write),
    .frame_err   (frame_err),
    .parity_err  (parity_err)
);

initial clk = 0;
always #10 clk = ~clk;

integer pass_count;
integer fail_count;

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
// TASK: cho N baud16 tick
// ===========================================================================
task wait_ticks;
    input integer n;
    integer i;
    begin
        for (i = 0; i < n; i = i + 1) begin
            @(posedge clk);
            while (baud16_en != 1'b1)
                @(posedge clk);
        end
    end
endtask

// ===========================================================================
// TASK: Phat 1 UART frame 
// ===========================================================================
reg fifo_write_seen;
// Monitor
always @(posedge clk) begin
    if (fifo_write) fifo_write_seen = 1'b1;  
end

task send_uart_frame;
    input [7:0] data;
    input       p_en;
    input       p_type;
    input [1:0] s_bits;

    integer t;
    reg par_bit;

    begin
        parity_en   = p_en;
        parity_type = p_type;
        stop_bits   = s_bits;
        fifo_write_seen = 1'b0;

        rxd = 1'b0;
        wait_ticks(16);

        for (t = 0; t < DATA_BITS; t = t + 1) begin
            rxd = data[t];
            wait_ticks(16);
        end

        if (p_en) begin
            par_bit = calc_parity(data, p_type);
            rxd = par_bit;
            wait_ticks(16);
        end

        rxd = 1'b1;
        if (s_bits == 2'b10) wait_ticks(32);
        else wait_ticks(16);
    end
endtask

// ===========================================================================
// TASK: Kiem tra fifo_write + fifo_data sau khi phat xong 1 frame hop le
// ===========================================================================
task check_rx_result;
    input [7:0] exp_data;
    input       exp_frame_err;
    input       exp_parity_err;

    begin
        // Kiem tra fifo_write
        if (exp_frame_err || exp_parity_err) begin
            if (fifo_write_seen == 1'b0) begin
                $display("[PASS] fifo_write = 0 khi co loi (frame_err = %0b parity_err = %0b)",
                    exp_frame_err, exp_parity_err);
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] fifo_write = 1 khi co loi (frame_err = %0b parity_err = %0b)",
                    exp_frame_err, exp_parity_err);
                fail_count = fail_count + 1;
            end
        end
        else begin
            if (fifo_write_seen == 1'b1) begin
                $display("[PASS] fifo_write = 1 khi nhan thanh cong");
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] fifo_write = 0 khi nhan thanh cong");
                fail_count = fail_count + 1;
            end

            if (fifo_data === exp_data) begin
                $display("[PASS] fifo_data = 0x%02h dung voi yeu cau (expected = 0x%02h)", 
                    fifo_data, exp_data);
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] fifo_data = 0x%02h khong dung voi yeu cau (expected = 0x%02h)", 
                    fifo_data, exp_data);
                fail_count = fail_count + 1;
            end
        end

        // Kiem tra frame_err
        if (frame_err == exp_frame_err) begin
            $display("[PASS] frame_err = %0b dung voi yeu cau (expected = %0b)", 
                frame_err, exp_frame_err);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] frame_err = %0b khong dung voi yeu cau (expected = %0b)", 
                frame_err, exp_frame_err);
            fail_count = fail_count + 1;
        end

        // Kiem tra parity_err
        if (parity_err == exp_parity_err) begin
            $display("[PASS] parity_err = %0b dung voi yeu cau (expected = %0b)",  
                parity_err, exp_parity_err);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] parity_err = %0b khong dung voi yeu cau (expected = %0b)", 
                parity_err, exp_parity_err);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// MAIN TEST
// ===========================================================================
initial begin
    $dumpfile("RX_Shift_Register_TB.vcd");
    $dumpvars(0, RX_Shift_Register_TB);

    rst_n       = 1'b0;
    rxd         = 1'b1;  
    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;
    pass_count  = 0;
    fail_count  = 0;
    fifo_write_seen = 0;

    @(posedge clk); #1;
    rst_n = 1'b1;

    // =======================================================================
    // TC1: No parity, 1 stop bit - 4 byte dac trung (0x55, 0xAA, 0x00, 0xFF)
    // =======================================================================
    $display("\n===== TC1: No parity, 1 stop bit, 4 byte dac trung =====");

    $display("--- Phat 0x55 ---");
    send_uart_frame(8'h55, 1'b0, 1'b0, 2'b01);
    check_rx_result(8'h55, 1'b0, 1'b0);

    $display("--- Phat 0xAA ---");
    send_uart_frame(8'hAA, 1'b0, 1'b0, 2'b01);
    check_rx_result(8'hAA, 1'b0, 1'b0);

    $display("--- Phat 0x00 ---");
    send_uart_frame(8'h00, 1'b0, 1'b0, 2'b01);
    check_rx_result(8'h00, 1'b0, 1'b0);

    $display("--- Phat 0xFF ---");
    send_uart_frame(8'hFF, 1'b0, 1'b0, 2'b01);
    check_rx_result(8'hFF, 1'b0, 1'b0);

    // =======================================================================
    // TC2: Parity even, 2 stop bits
    // =======================================================================
    $display("\n===== TC2: Parity even, 2 stop bits =====");

    $display("--- Phat 0xA5 ---");
    send_uart_frame(8'hA5, 1'b1, 1'b0, 2'b10);
    check_rx_result(8'hA5, 1'b0, 1'b0);

    $display("--- Phat 0x3C ---");
    send_uart_frame(8'h3C, 1'b1, 1'b0, 2'b10);
    check_rx_result(8'h3C, 1'b0, 1'b0);

    // =======================================================================
    // TC3: Parity odd, 1 stop bit
    // =======================================================================
    $display("\n===== TC3: Parity odd, 1 stop bit =====");

    $display("--- Phat 0x81 ---");
    send_uart_frame(8'h81, 1'b1, 1'b1, 2'b01);
    check_rx_result(8'h81, 1'b0, 1'b0);

    $display("--- Phat 0x7E ---");
    send_uart_frame(8'h7E, 1'b1, 1'b1, 2'b01);
    check_rx_result(8'h7E, 1'b0, 1'b0);

    // =======================================================================
    // TC4: Parity error
    // =======================================================================
    $display("\n===== TC4: Parity error =====");

    $display("--- Phat 0xB3 voi parity sai ---");
    // Gui voi parity_type = 1 (odd) nhung DUT config la even
    parity_en   = 1'b1;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    begin 
        fifo_write_seen = 0;
        rxd = 1'b0;
        wait_ticks(16);
        begin : send_data
            integer t;
            for (t = 0; t < DATA_BITS; t = t + 1) begin
                rxd = 8'hB3 >> t & 1'b1;
                wait_ticks(16);
            end
        end
        rxd = calc_parity(8'hB3, 1'b01);
        wait_ticks(16);
        rxd = 1'b1;
        wait_ticks(16);
    end
    check_rx_result(8'hB3, 1'b0, 1'b1);
    wait_ticks(16);

    // =======================================================================
    // TC5: Frame error
    // =======================================================================
    $display("\n===== TC5: Frame error =====");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b10;

    begin
        $display("--- Phat 0xE6 ---");
        fifo_write_seen = 0;
        rxd = 1'b0;
        wait_ticks(16);
        // Data bits 0xE6
        begin : send_data02
            integer t2;
            for (t2 = 0; t2 < DATA_BITS; t2 = t2 + 1) begin
                rxd = 8'hE6 >> t2 & 1'b1;
                wait_ticks(16);
            end
        end

        rxd = 1'b0;
        wait_ticks(16);
        rxd = 1'b1;
        wait_ticks(16);
    end

    begin
        if (frame_err == 1'b1) begin
            $display("[PASS] frame_err = 1 khi stop bit sai");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] frame_err = 0 khi stop bit sai");
            fail_count = fail_count + 1;
        end

        if (fifo_write == 1'b0) begin
            $display("[PASS] fifo_write = 0 khi co frame error");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] fifo_write = 1 khi co frame error");
            fail_count = fail_count + 1;
        end
    end
    wait_ticks(16);

    // =======================================================================
    // TC6: False start bit 
    // =======================================================================
    $display("\n===== TC6: False start bit =====");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    fifo_write_seen = 0;
    rxd = 1'b0;
    wait_ticks(5);
    rxd = 1'b1;
    wait_ticks(16);

    $display("--- Sau false start: Gui 0xD4 hop le ---");
    send_uart_frame(8'hD4, 1'b0, 1'b0, 2'b01);
    check_rx_result(8'hD4, 1'b0, 1'b0);

    // =======================================================================
    // TC7: Reset giua frame dang nhan
    // =======================================================================
    $display("\n===== TC7: Reset giua frame dang nhan =====");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    fifo_write_seen = 0;
    rxd = 1'b0;        // start bit
    wait_ticks(16);
    rxd = 1'b1;        // bit 0
    wait_ticks(16);
    rxd = 1'b0;        // bit 1
    wait_ticks(16);
    rxd = 1'b1;        // bit 2
    wait_ticks(16);     

    rst_n = 1'b0;
    repeat(10) @(posedge clk); #1;
    rst_n = 1'b1;
    rxd   = 1'b1;

    @(posedge clk); #1;
    if (fifo_write == 1'b0) begin
        $display("[PASS] Sau rst_n: fifo_write = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: fifo_write = %0b (expected = 0)", fifo_write);
        fail_count = fail_count + 1;
    end

    if (frame_err == 1'b0) begin
        $display("[PASS] Sau rst_n: frame_err = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: frame_err = %0b (expected = 0)", frame_err);
        fail_count = fail_count + 1;
    end

    if (parity_err == 1'b0) begin
        $display("[PASS] Sau rst_n: parity_err = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: parity_err = %0b (expected = 0)", parity_err);
        fail_count = fail_count + 1;
    end

    wait_ticks(16);
    $display("--- Gui 0x7E sau reset ---");
    send_uart_frame(8'h7E, 1'b0, 1'b0, 2'b01);
    check_rx_result(8'h7E, 1'b0, 1'b0);

    // =======================================================================
    // SUMMARY
    // =======================================================================
    wait_ticks(16);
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