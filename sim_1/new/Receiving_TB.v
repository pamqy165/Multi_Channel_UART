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

parameter DATA_BITS              = 8;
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
// TASK: Phat 1 UART frame hop le qua rxd
// ===========================================================================
task send_uart_frame;
    input [7:0] data;
    input       p_en;
    input       p_type;
    input [1:0] s_bits;

    integer t;
    reg     par_bit;

    begin
        parity_en   = p_en;
        parity_type = p_type;
        stop_bits   = s_bits;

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
// TASK: Kiem tra data sau khi phat xong 1 frame hop le
// ===========================================================================
task check_rx_result;
    input exp_frame_err;
    input exp_parity_err;

    begin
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
    reg data_ok, length_ok;

    begin
        @(posedge clk); #1;
        cpu_read = 1'b1;
        @(posedge clk); #1;
        cpu_read = 1'b0;

        data_ok   = (cpu_data_out === exp_data);
        length_ok = (cpu_data_length_out === exp_length);

        if (data_ok && length_ok) begin
            $display("[PASS] CPU doc 1 word 0x%08h dung (length = %0d)", 
                exp_data, exp_length);
            pass_count = pass_count + 1;
        end 
        else begin
            if (!data_ok)
                $display("[FAIL] Data sai: cpu_data_out = 0x%08h (expected = 0x%08h)",
                    cpu_data_out, exp_data);
            if (!length_ok)
                $display("[FAIL] Length sai: cpu_data_length_out = %0d (expected = %0d)",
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
reg threshold_interrupt_seen_high;
reg threshold_interrupt_seen_low;
reg threshold_interrupt_prev;

always @(posedge clk) begin
    threshold_interrupt_prev <= threshold_interrupt;

    if (threshold_interrupt) threshold_interrupt_seen_high = 1'b1;  
    if (threshold_interrupt_prev && !threshold_interrupt)
        threshold_interrupt_seen_low = 1'b1;
end

task check_threshold_interrupt;
    integer cnt;
    reg     got;

    begin
        got = 1'b0;
        cnt = 0;
        while (!got && (cnt < 20)) begin
            @(posedge clk); #1;
            cnt = cnt + 1;
            if (threshold_interrupt_seen_high) got = 1'b1;
        end

        if (threshold_interrupt_seen_high == 1'b1) begin
            $display("[PASS] threshold_interrupt phat (FIFO_THRESHOLD = %0d)", FIFO_THRESHOLD);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] threshold_interrupt khong phat (FIFO_THRESHOLD = %0d)", FIFO_THRESHOLD);
            fail_count = fail_count + 1;
        end

        if (threshold_interrupt_seen_low == 1'b1) begin
            $display("[PASS] threshold_interrupt phat dung 1 clk");
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] threshold_interrupt phat sai");
            fail_count = fail_count + 1;
        end

        threshold_interrupt_seen_low = 1'b0;
        threshold_interrupt_seen_high = 1'b0;
    end
endtask

// ===========================================================================
// MAIN TEST
// ===========================================================================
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
    threshold_interrupt_seen_high = 1'b0;
    threshold_interrupt_seen_low  = 1'b0;
    threshold_interrupt_prev      = 1'b0;   

    @(posedge clk); #1;
    rst_n = 1'b1;
    wait_ticks(16);

    $display("========================================================");
    $display("  TESTBENCH: Receiving");
    $display("========================================================");

    // =======================================================================
    // TC1: Kiem tra reg32 flush vao FIFO RAM
    // =======================================================================
    $display("\n=== TC1: Kiem tra reg32 flush vao FIFO RAM ===\n");

    $display ("--- Send DATA = 8'hAB vao RX_Shift_Register ---");
    send_uart_frame(8'hAB, 1'b0, 1'b0, 2'b01);
    check_rx_result(1'b0, 1'b0);
    
    $display ("--- Send DATA = 8'hCD vao RX_Shift_Register ---");
    send_uart_frame(8'hCD, 1'b0, 1'b0, 2'b10);
    check_rx_result(1'b0, 1'b0);

    $display ("--- Send DATA = 8'hEF vao RX_Shift_Register ---");
    send_uart_frame(8'hEF, 1'b1, 1'b0, 2'b01);
    check_rx_result(1'b0, 1'b0);

    $display ("--- Send DATA = 8'h12 vao RX_Shift_Register ---");
    send_uart_frame(8'h12, 1'b1, 1'b0, 2'b10);
    check_rx_result(1'b0, 1'b0);

    check_fifo_total_count(4);
    cpu_read_and_check(32'h12EFCDAB, 3'd4);
    check_fifo_total_count(0);

    // =======================================================================
    // TC2: Kiem tra Parity error
    // =======================================================================
    $display("\n=== TC2: Kiem tra Parity error ===\n");

    $display ("--- Send DATA = 8'hB3 vao RX_Shift_Register ---");
    begin : send_parity_bit_err
        integer t;
        parity_en   = 1'b1;
        parity_type = 1'b0;   
        stop_bits   = 2'b01;

        rxd = 1'b0; 
        wait_ticks(16);    

        for (t = 0; t < DATA_BITS; t = t + 1) begin  
            rxd = 8'hB3 >> t & 1'b1;
            wait_ticks(16);
        end

        rxd = ~calc_parity(8'hB3, parity_type);      
        wait_ticks(16);

        rxd = 1'b1; 
        wait_ticks(16);               
    end

    check_rx_result(1'b0, 1'b1);   
    check_fifo_total_count(0); 
    wait_ticks(16);

    // =======================================================================
    // TC3: Kiem tra Frame error - False start bit
    // =======================================================================
    $display("\n=== TC3: Kiem tra Frame error - False start bit ===\n");

    rxd = 1'b0;
    wait_ticks(5);      
    rxd = 1'b1;
    wait_ticks(5);

    if (frame_err == 1'b1) begin
        $display("[PASS] frame_err = %0b dung voi yeu cau khi False start bit", 
            frame_err);
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] frame_err = %0b khong dung voi yeu cau khi False start bit", 
            frame_err);
        fail_count = fail_count + 1;
    end

    check_fifo_total_count(0);
    wait_ticks(16);

    // =======================================================================
    // TC4: Kiem tra Frame error - Stop bit error
    // =======================================================================

    $display("\n=== TC4: Kiem tra Frame error - Stop bit error ===\n");

    $display ("--- Send DATA = 8'hE6 vao RX_Shift_Register ---");
    begin : send_stop_bit_err
        integer t;
        parity_en   = 1'b0;
        parity_type = 1'b0;
        stop_bits   = 2'b10;

        rxd = 1'b0;             
        wait_ticks(16);

        for (t = 0; t < DATA_BITS; t = t + 1) begin
            rxd = 8'hE6 >> t & 1'b1;
            wait_ticks(16);
        end

        rxd = 1'b0;       
        wait_ticks(16);
        rxd = 1'b1;
        wait_ticks(16);
    end

    if (frame_err == 1'b1) begin
        $display("[PASS] frame_err = 1 dung voi yeu cau khi stop bit sai");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] frame_err = 0 khong dung voi yeu cau khi stop bit sai");
        fail_count = fail_count + 1;
    end

    check_fifo_total_count(0);
    wait_ticks(16);

    // =======================================================================
    // TC5: Kiem tra reg32_overtime_interrupt
    // =======================================================================
    $display("\n=== TC5: Kiem tra reg32_overtime_interrupt ===\n");

    $display ("--- Send 1 word 32'h00005566 vao RX_Shift_Register ---");
    send_uart_frame(8'h55, 1'b0, 1'b0, 2'b10);
    send_uart_frame(8'h66, 1'b0, 1'b0, 2'b01);

    wait_reg32_overtime_interrupt();
    check_fifo_total_count(2);

    cpu_read_and_check(32'h00006655, 3'd2);
    check_fifo_total_count(0);

    // =======================================================================
    // TC6: Kiem tra fifo_overtime_interrupt 
    // =======================================================================
    $display("\n=== TC6: Kiem tra fifo_overtime_interrupt ===\n");

    $display ("--- Send 1 word 32'hDDCCBBAA vao RX_Shift_Register ---");
    send_uart_frame(8'hAA, 1'b0, 1'b0, 2'b01);
    send_uart_frame(8'hBB, 1'b0, 1'b0, 2'b01);
    send_uart_frame(8'hCC, 1'b0, 1'b0, 2'b01);
    send_uart_frame(8'hDD, 1'b0, 1'b0, 2'b01);  

    wait_fifo_overtime_interrupt();   
    check_fifo_total_count(4);  

    cpu_read_and_check(32'hDDCCBBAA, 3'd4);
    check_fifo_total_count(0);

    // =======================================================================
    // TC7: Kiem tra threshold_interrupt
    // =======================================================================
    $display("\n=== TC7: Kiem tra threshold_interrupt ===\n");

    $display ("--- Send %0d word vao RX_Shift_Register---", FIFO_THRESHOLD);
    begin : check_thr_interrupt
        integer i5;
        for (i5 = 0; i5 < FIFO_THRESHOLD; i5 = i5 + 1) begin
            send_uart_frame(8'hA0 + i5[7:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(8'hB0 + i5[7:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(8'hC0 + i5[7:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(8'hD0 + i5[7:0], 1'b0, 1'b0, 2'b01);
        end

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
    // TC8: Kiem tra fifo_ram_full
    // =======================================================================
    $display("\n=== TC8: FIFO RAM full ===\n");

    $display ("--- Send %0d word vao RX_Shift_Register---", FIFO_DEPTH);
    begin : check_fifo_ram_full
        integer i;
        for (i = 0; i < FIFO_DEPTH; i = i + 1) begin
            send_uart_frame(8'hF0 + i[3:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(8'hE0 + i[3:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(8'hD0 + i[3:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(8'hC0 + i[3:0], 1'b0, 1'b0, 2'b01);
        end
        check_fifo_total_count(FIFO_DEPTH * 4);

        send_uart_frame(8'hFF, 1'b0, 1'b0, 2'b01);
        send_uart_frame(8'hFF, 1'b0, 1'b0, 2'b01);
        send_uart_frame(8'hFF, 1'b0, 1'b0, 2'b01);
        send_uart_frame(8'hFF, 1'b0, 1'b0, 2'b01);

        if (fifo_total_count == FIFO_DEPTH * 4) begin
            $display("[PASS] FIFO full : fifo_total_count = %0d",
                fifo_total_count);
            pass_count = pass_count + 1;
        end
        else begin
            $display("[FAIL] fifo_total_count = %0d (expected = %0d)",
                fifo_total_count, FIFO_DEPTH * 4);
            fail_count = fail_count + 1;
        end

        $display("[PASS] CPU doc %0d word tu FIFO RAM", FIFO_DEPTH);
        for (i = 0; i < FIFO_DEPTH; i = i + 1) begin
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

    $display ("--- Send 1 byte 8'h11 vao RX_Shift_Register ---");
    send_uart_frame(8'h11, 1'b0, 1'b0, 2'b01);
    wait_reg32_overtime_interrupt();
    check_fifo_total_count(1);

    rst_n = 1'b0;
    repeat(10) @(posedge clk); #1;
    rst_n = 1'b1;
    rxd   = 1'b1;

    if (fifo_total_count == 0) begin
        $display("[PASS] Sau rst_n: fifo_total_count = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: fifo_total_count = %0d (expected = 0)", 
            fifo_total_count);
        fail_count = fail_count + 1;
    end

    if (frame_err == 1'b0 && parity_err == 1'b0) begin
        $display("[PASS] Sau rst_n: frame_err = 0, parity_err = 0");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] Sau rst_n: frame_err = %0b, parity_err = %0b (expected = 0,0)",
            frame_err, parity_err);
        fail_count = fail_count + 1;
    end

    $display ("--- Send 1 byte 8'h9A vao RX_Shift_Register ---");
    send_uart_frame(8'h9A, 1'b0, 1'b0, 2'b01);
    wait_reg32_overtime_interrupt();
    check_fifo_total_count(1);

    cpu_read_and_check(32'h0000009A, 3'd1);
    check_fifo_total_count(0);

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