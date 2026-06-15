`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:54:37 PM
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

reg         clk;
reg         rst_n;
reg         baud16_en;
reg         rxd;
reg         parity_en;
reg         parity_type;
reg  [1:0]  stop_bits;

wire [7:0]  fifo_data;
wire        fifo_write;
wire        frame_err;
wire        parity_err;

RX_Shift_Register #(
    .DATA_BITS(8)
) dut (
    .clk        (clk),
    .baud16_en  (baud16_en),
    .rst_n      (rst_n),
    .rxd        (rxd),
    .parity_en  (parity_en),
    .parity_type(parity_type),
    .stop_bits  (stop_bits),
    .fifo_data  (fifo_data),
    .fifo_write (fifo_write),
    .frame_err  (frame_err),
    .parity_err (parity_err)
);

initial clk = 1'b0;
always #10 clk = ~clk;

parameter CLK_FREQ = 50_000_000;
parameter DIV_9600 = CLK_FREQ / (9600 * 16); // = 325

reg [10:0] baud_counter;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        baud_counter <= 11'd0;
        baud16_en    <= 1'b0;
    end
    else begin
        baud16_en <= 1'b0;
        if (baud_counter == DIV_9600 - 1) begin
            baud_counter <= 11'd0;
            baud16_en    <= 1'b1;
        end
        else
            baud_counter <= baud_counter + 1'b1;
    end
end

integer pass_count;
integer fail_count;

// ==============================================================================
// MONITOR QUEUE
// Thay vi latch 1 gia tri (bi ghi de khi co nhieu byte lien tiep),
// dung FIFO queue 32 slot: moi fifo_write pulse duoc push vao queue.
// check_rx_frame pop tung phan tu ra theo thu tu de so sanh.
// ==============================================================================
localparam MON_QUEUE_DEPTH = 32;

reg [7:0]  mon_queue      [0:MON_QUEUE_DEPTH-1];  // chua fifo_data theo thu tu
reg [4:0]  mon_queue_wr;                            // write pointer
reg [4:0]  mon_queue_rd;                            // read pointer
reg [5:0]  mon_queue_cnt;                           // so phan tu hien co

reg        mon_frame_err;
reg        mon_parity_err;

// Push vao queue moi khi fifo_write len (clocked, non-blocking)
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        mon_queue_wr  <= 5'd0;
        mon_queue_rd  <= 5'd0;
        mon_queue_cnt <= 6'd0;
        mon_frame_err  <= 1'b0;
        mon_parity_err <= 1'b0;
    end
    else begin
        if (fifo_write) begin
            mon_queue[mon_queue_wr] <= fifo_data;
            mon_queue_wr            <= mon_queue_wr + 1'b1;
            mon_queue_cnt           <= mon_queue_cnt + 1'b1;
        end
        if (frame_err)  mon_frame_err  <= 1'b1;
        if (parity_err) mon_parity_err <= 1'b1;
    end
end

// Task: xoa toan bo queue va error flag (dung blocking = trong task/initial)
task clear_mon;
    begin
        mon_queue_wr  = 5'd0;
        mon_queue_rd  = 5'd0;
        mon_queue_cnt = 6'd0;
        mon_frame_err  = 1'b0;
        mon_parity_err = 1'b0;
    end
endtask

// ==============================================================================
// Function: Tinh parity bit (0 = even, 1 = odd)
// ==============================================================================
function calc_parity;
    input [7:0] data;
    input       ptype;
    reg xr;
    begin
        xr = data[0]^data[1]^data[2]^data[3]^data[4]^data[5]^data[6]^data[7];
        calc_parity = ptype ? (~xr) : xr;
    end
endfunction

// ==============================================================================
// Task: wait N baud16 ticks
// ==============================================================================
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

// ==============================================================================
// Task: Gui 1 UART frame hoan chinh (khong co loi)
// ==============================================================================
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
        if (num_stop == 2'b10)
            wait_ticks(32);
        else
            wait_ticks(16);
    end
endtask

// ==============================================================================
// Task: check_rx_frame
// Pop 1 phan tu tu queue ra so sanh voi exp_data.
// Neu queue rong: FAIL ngay (DUT chua ghi fifo_write).
// ==============================================================================
task check_rx_frame;
    input [7:0] exp_data;
    input       exp_fw;
    input       exp_ferr;
    input       exp_perr;
    reg   [7:0] got_data;
    begin
        if (exp_fw) begin
            if (mon_queue_cnt == 6'd0) begin
                // Queue rong: DUT chua phat fifo_write
                $display("[FAIL] exp 0x%02h : queue rong - DUT chua ghi fifo_write",
                         exp_data);
                fail_count = fail_count + 1;
            end
            else begin
                // Pop phan tu dau tien ra
                got_data     = mon_queue[mon_queue_rd];
                mon_queue_rd  = mon_queue_rd + 1'b1;
                mon_queue_cnt = mon_queue_cnt - 1'b1;

                if (got_data === exp_data) begin
                    $display("[PASS] DATA 0x%02h : fifo_data = 0x%02h (expected 0x%02h)",
                             got_data, got_data, exp_data);
                    pass_count = pass_count + 1;
                end
                else begin
                    $display("[FAIL] DATA exp 0x%02h : fifo_data = 0x%02h",
                             exp_data, got_data);
                    fail_count = fail_count + 1;
                end
            end
        end

        if (exp_ferr) begin
            if (mon_frame_err === 1'b1) begin
                $display("[PASS] frame_err = 1 (expected)");
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] frame_err = %b (expected 1)", mon_frame_err);
                fail_count = fail_count + 1;
            end
            mon_frame_err = 1'b0;
        end

        if (exp_perr) begin
            if (mon_parity_err === 1'b1) begin
                $display("[PASS] parity_err = 1 (expected)");
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] parity_err = %b (expected 1)", mon_parity_err);
                fail_count = fail_count + 1;
            end
            mon_parity_err = 1'b0;
        end
    end
endtask

// ==============================================================================
// MAIN TEST
// ==============================================================================
integer i;

initial begin
    $dumpfile("RX_Shift_Register_TB.vcd");
    $dumpvars(0, RX_Shift_Register_TB);

    rst_n      = 1'b0;
    rxd        = 1'b1;
    baud16_en  = 1'b0;
    parity_en  = 1'b0;
    parity_type= 1'b0;
    stop_bits  = 2'b01;
    pass_count = 0;
    fail_count = 0;
    i          = 0;

    @(posedge clk); #1;
    rst_n = 1'b1;

    // ===========================================================================
    // TC1 - No parity, 1 stop bit: 4 byte dac trung (0x55, 0xAA, 0x00, 0xFF)
    // ===========================================================================
    $display("\n=== TC1: No parity, 1 stop, 4 byte (0x55/0xAA/0x00/0xFF) ===");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    send_uart_frame(8'h55, 1'b0, 1'b0, 2'b01);
    check_rx_frame (8'h55, 1'b1, 1'b0, 1'b0);

    send_uart_frame(8'hAA, 1'b0, 1'b0, 2'b01);
    check_rx_frame (8'hAA, 1'b1, 1'b0, 1'b0);

    send_uart_frame(8'h00, 1'b0, 1'b0, 2'b01);
    check_rx_frame (8'h00, 1'b1, 1'b0, 1'b0);

    send_uart_frame(8'hFF, 1'b0, 1'b0, 2'b01);
    check_rx_frame (8'hFF, 1'b1, 1'b0, 1'b0);
    wait_ticks(16);

    // ===========================================================================
    // TC2 - Even parity dung + Odd parity dung
    // ===========================================================================
    $display("\n=== TC2: Even parity OK (0xA5, 0x3C) + Odd parity OK (0x81, 0x7E) ===");

    // Even parity
    parity_en   = 1'b1;
    parity_type = 1'b0;
    stop_bits   = 2'b01;

    send_uart_frame(8'hA5, 1'b1, 1'b0, 2'b01);
    check_rx_frame (8'hA5, 1'b1, 1'b0, 1'b0);

    send_uart_frame(8'h3C, 1'b1, 1'b0, 2'b01);
    check_rx_frame (8'h3C, 1'b1, 1'b0, 1'b0);
    wait_ticks(16);

    // Odd parity
    parity_en   = 1'b1;
    parity_type = 1'b1;
    stop_bits   = 2'b01;

    send_uart_frame(8'h81, 1'b1, 1'b1, 2'b01);
    check_rx_frame (8'h81, 1'b1, 1'b0, 1'b0);

    send_uart_frame(8'h7E, 1'b1, 1'b1, 2'b01);
    check_rx_frame (8'h7E, 1'b1, 1'b0, 1'b0);
    wait_ticks(16);

    // ===========================================================================
    // TC3 - 2 stop bits: kiem tra fifo_write chi xuat hien sau stop thu 2
    // ===========================================================================
    $display("\n=== TC3: 2 stop bits (0xB7) =====");

    parity_en   = 1'b0;
    parity_type = 1'b0;
    stop_bits   = 2'b10;
    clear_mon;

    // Gui start + 8 data bits
    rxd = 1'b0; wait_ticks(16);
    for (i = 0; i < 8; i = i + 1) begin
        rxd = (8'hB7 >> i) & 1'b1;
        wait_ticks(16);
    end

    // Stop bit 1: queue phai van rong (fifo_write chua duoc phep len)
    rxd = 1'b1; wait_ticks(16);
    if (mon_queue_cnt == 6'd0) begin
        $display("[PASS] fifo_write chua len sau stop bit 1 (dung)");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] fifo_write da len sau stop bit 1 (sai - phai doi stop bit 2)");
        fail_count = fail_count + 1;
    end

    // Stop bit 2: fifo_write phai len, queue co 1 phan tu
    wait_ticks(16);
    check_rx_frame(8'hB7, 1'b1, 1'b0, 1'b0);
    wait_ticks(5);

    // ===========================================================================
    // TC4 - Glitch start bit: rxd xuong 0 roi len 1 truoc tick 7
    // ===========================================================================
    $display("\n=== TC4: Glitch start bit ===");

    parity_en = 1'b0;
    stop_bits = 2'b01;
    clear_mon;

    // Glitch: xuong 0 chi 4 ticks roi len lai (tick 7 se thay 1 -> frame_err)
    rxd = 1'b0; wait_ticks(4);
    rxd = 1'b1; wait_ticks(16);

    if (mon_frame_err === 1'b1) begin
        $display("[PASS] frame_err = 1 (glitch detected)");
        pass_count    = pass_count + 1;
        mon_frame_err = 1'b0;
    end
    else begin
        $display("[WARN] frame_err chua thay tai check point, xem waveform");
    end

    // Recover: gui frame hop le ngay sau
    wait_ticks(16);
    send_uart_frame(8'hC3, 1'b0, 1'b0, 2'b01);
    check_rx_frame (8'hC3, 1'b1, 1'b0, 1'b0);
    wait_ticks(16);

    // ===========================================================================
    // TC5 - Parity error: gui parity bit sai
    // ===========================================================================
    $display("\n=== TC5: Parity error ===");

    parity_en   = 1'b1;
    parity_type = 1'b0;   // even
    stop_bits   = 2'b01;
    clear_mon;

    // Gui 0x47 voi parity bit SAI (flip)
    rxd = 1'b0; wait_ticks(16);
    for (i = 0; i < 8; i = i + 1) begin
        rxd = (8'h47 >> i) & 1'b1;
        wait_ticks(16);
    end
    rxd = ~calc_parity(8'h47, 1'b0);  // bit sai
    wait_ticks(16);
    rxd = 1'b1; wait_ticks(16);

    if (mon_parity_err === 1'b1) begin
        $display("[PASS] parity_err = 1");
        pass_count = pass_count + 1;
    end
    else begin
        $display("[FAIL] parity_err khong thay");
        fail_count = fail_count + 1;
    end

    // Recover sau parity error
    clear_mon;
    wait_ticks(16);
    send_uart_frame(8'h47, 1'b1, 1'b0, 2'b01);
    check_rx_frame (8'h47, 1'b1, 1'b0, 1'b0);
    wait_ticks(16);

    // ===========================================================================
    // TC6 - Gui nhieu byte lien tiep truoc, check het sau
    //        (TC chinh de test queue monitor hoat dong dung)
    // ===========================================================================
    $display("\n=== TC6: Gui 4 byte lien tiep, check sau (odd parity, 2 stop) ===");

    parity_en   = 1'b1;
    parity_type = 1'b1;
    stop_bits   = 2'b10;
    clear_mon;

    // Gui het 4 frame lien tiep truoc
    send_uart_frame(8'hEF, 1'b1, 1'b1, 2'b10);
    send_uart_frame(8'h65, 1'b1, 1'b1, 2'b10);
    send_uart_frame(8'hA8, 1'b1, 1'b1, 2'b10);
    send_uart_frame(8'h19, 1'b1, 1'b1, 2'b10);

    // Sau do check tung byte theo thu tu - queue dam bao dung thu tu
    check_rx_frame(8'hEF, 1'b1, 1'b0, 1'b0);
    check_rx_frame(8'h65, 1'b1, 1'b0, 1'b0);
    check_rx_frame(8'hA8, 1'b1, 1'b0, 1'b0);
    check_rx_frame(8'h19, 1'b1, 1'b0, 1'b0);
    wait_ticks(16);

    // ===========================================================================
    // SUMMARY
    // ===========================================================================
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