`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/08/2026 10:11:52 PM
// Design Name: 
// Module Name: CPU_Interface_TB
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

module CPU_Interface_TB;

parameter CLK_FREQ               = 50_000_000;
parameter NUM_CHANNELS           = 16;
parameter CHANNEL_WIDTH          = 4;
parameter DATA_BITS              = 8;
parameter FIFO_DEPTH             = 64;
parameter FIFO_DEPTH_WIDTH       = 6;
parameter FIFO_THRESHOLD         = 16;
parameter REG32_OVERTIME_TIMEOUT = 16 * 12 + 20;
parameter REG32_OVERTIME_WIDTH   = 8;
parameter FIFO_OVERTIME_TIMEOUT  = 16 * 12 * 4 + 20;
parameter FIFO_OVERTIME_WIDTH    = 10;
parameter IC_FIFO_DEPTH          = 16;
parameter IC_FIFO_WIDTH          = 3;

localparam [2:0]
    REG_TX_WRITE = 3'h0,
    REG_RX_READ  = 3'h1,
    REG_BAUD     = 3'h2,
    REG_IC_ACK   = 3'h3,
    REG_CONFIG   = 3'h4;

localparam [1:0]
    INT_NULL         = 2'd0,
    RX_THRESHOLD     = 2'd1,
    RX_FIFO_OVERTIME = 2'd2,
    TX_THRESHOLD     = 2'd3;

reg                     clk;
reg                     rst_n;
reg                     cpu_write;
reg                     cpu_read;
reg  [6:0]              cpu_addr;
reg  [31:0]             cpu_write_data;
reg  [2:0]              cpu_write_length;
reg  [2:0]              cpu_baud_select;
reg  [NUM_CHANNELS-1:0] rxd;
reg                     cpu_config_parity_en;
reg                     cpu_config_parity_type;
reg  [1:0]              cpu_config_stop_bits;

wire [31:0]              cpu_read_data;
wire [2:0]               cpu_read_length;
wire                     cpu_read_valid;
wire                     interrupt_request;
wire [NUM_CHANNELS-1:0]  txd;
wire [NUM_CHANNELS-1:0]  frame_err;
wire [NUM_CHANNELS-1:0]  parity_err;

wire                       interrupt_signal;
wire [1:0]                 interrupt_type;
wire [CHANNEL_WIDTH-1:0]   interrupt_channel;
wire [NUM_CHANNELS-1:0]    baud16_en;
wire [NUM_CHANNELS-1:0]    tx_busy;
wire [NUM_CHANNELS-1:0]    tx_threshold_interrupt;
wire [NUM_CHANNELS-1:0]    rx_threshold_interrupt;
wire [NUM_CHANNELS-1:0]    rx_reg32_overtime_interrupt;
wire [NUM_CHANNELS-1:0]    rx_fifo_overtime_interrupt;

CPU_Interface #(
    .CLK_FREQ               (CLK_FREQ),
    .NUM_CHANNELS           (NUM_CHANNELS),
    .CHANNEL_WIDTH          (CHANNEL_WIDTH),
    .DATA_BITS              (DATA_BITS),
    .FIFO_DEPTH             (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH       (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD         (FIFO_THRESHOLD),
    .REG32_OVERTIME_TIMEOUT (REG32_OVERTIME_TIMEOUT),
    .REG32_OVERTIME_WIDTH   (REG32_OVERTIME_WIDTH),
    .FIFO_OVERTIME_TIMEOUT  (FIFO_OVERTIME_TIMEOUT),
    .FIFO_OVERTIME_WIDTH    (FIFO_OVERTIME_WIDTH),
    .IC_FIFO_DEPTH          (IC_FIFO_DEPTH),
    .IC_FIFO_WIDTH          (IC_FIFO_WIDTH)
) dut (
    .clk                    (clk),
    .rst_n                  (rst_n),
    .cpu_write              (cpu_write),
    .cpu_read               (cpu_read),
    .cpu_addr               (cpu_addr),
    .cpu_write_data         (cpu_write_data),
    .cpu_write_length       (cpu_write_length),
    .cpu_baud_select        (cpu_baud_select),
    .rxd                    (rxd),
    .cpu_config_parity_en   (cpu_config_parity_en),
    .cpu_config_parity_type (cpu_config_parity_type),
    .cpu_config_stop_bits   (cpu_config_stop_bits),

    .cpu_read_data                (cpu_read_data),
    .cpu_read_length              (cpu_read_length),
    .cpu_read_valid               (cpu_read_valid),
    .interrupt_request            (interrupt_request),
    .txd                          (txd),
    .frame_err                    (frame_err),
    .parity_err                   (parity_err),

    .interrupt_signal             (interrupt_signal),
    .interrupt_type               (interrupt_type),
    .interrupt_channel            (interrupt_channel),
    .baud16_en                    (baud16_en),
    .tx_busy                      (tx_busy),
    .tx_threshold_interrupt       (tx_threshold_interrupt),
    .rx_threshold_interrupt       (rx_threshold_interrupt),
    .rx_reg32_overtime_interrupt  (rx_reg32_overtime_interrupt),
    .rx_fifo_overtime_interrupt   (rx_fifo_overtime_interrupt)
);

initial clk = 1'b0;
always #10 clk = ~clk;     // 50 MHz

integer pass_count;
integer fail_count;

// ===========================================================================
// TASK: Cho N tick baud16_en cua 1 channel
// ===========================================================================
task automatic wait_dut_ticks;
    input integer ch;
    input integer n;
    integer i;
    begin
        for (i = 0; i < n; i = i + 1) begin
            @(posedge clk);
            while (baud16_en[ch] !== 1'b1) @(posedge clk);
        end
    end
endtask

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
// TASK: CPU ghi baud rate cho 1 channel
// ===========================================================================
task automatic cpu_write_baud;
    input [CHANNEL_WIDTH-1:0] ch;
    input [2:0] sel;
    begin
        @(posedge clk); #1;
        cpu_addr        = {ch, REG_BAUD};
        cpu_baud_select = sel;
        cpu_write       = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;
    end
endtask

// ===========================================================================
// TASK: CPU ghi config (parity/stop_bits) cho 1 channel
// ===========================================================================
task automatic cpu_write_config;
    input [CHANNEL_WIDTH-1:0] ch;
    input       p_en;
    input       p_type;
    input [1:0] s_bits;
    begin
        @(posedge clk); #1;
        cpu_addr                = {ch, REG_CONFIG};
        cpu_config_parity_en    = p_en;
        cpu_config_parity_type  = p_type;
        cpu_config_stop_bits    = s_bits;
        cpu_write               = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Kiem tra interrupt_signal/type/channel sau khi ack
// ===========================================================================
task automatic cpu_ack_and_check_irq;
    input [CHANNEL_WIDTH-1:0] exp_channel;
    input [1:0]                exp_type;
    begin
        @(posedge clk); #1;
        cpu_addr  = {4'd0, REG_IC_ACK};
        cpu_write = 1'b1;
        @(posedge clk); #1;
        cpu_write = 1'b0;

        if (!interrupt_signal) begin
            $display("[FAIL] interrupt_signal khong len sau cpu_ack");
            fail_count = fail_count + 1;
        end else begin
            if (interrupt_channel === exp_channel) begin
                $display("[PASS] interrupt_channel = %0d (expected = %0d)",
                    interrupt_channel, exp_channel);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] interrupt_channel = %0d (expected = %0d)",
                    interrupt_channel, exp_channel);
                fail_count = fail_count + 1;
            end

            if (interrupt_type === exp_type) begin
                $display("[PASS] interrupt_type = %0d (expected = %0d)",
                    interrupt_type, exp_type);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] interrupt_type = %0d (expected = %0d)",
                    interrupt_type, exp_type);
                fail_count = fail_count + 1;
            end

            @(posedge clk); #1;
            if (interrupt_request == 1'b1) begin
                $display("[PASS] interrupt_request = 1 sau ack (interrupt_channel = %0d - interrupt_type = %0d)",
                    interrupt_channel, exp_type);
                pass_count = pass_count + 1;
            end 
            else begin
                $display("[FAIL] interrupt_request = 0 sau ack (interrupt_channel = %0d - interrupt_type = %0d)",
                    interrupt_channel, exp_type);
                fail_count = fail_count + 1;
            end
        end
    end
endtask

// ===========================================================================
// TASK: CPU doc 1 word tu RX FIFO cua 1 channel
// ===========================================================================
task automatic cpu_read_rx;
    input  [CHANNEL_WIDTH-1:0] ch;
    input [31:0] data_out;
    input [2:0] length_out;
    integer timeout;
    begin
        $display("--- CPU doc 1 word tu RX CH%0d : 0x%08h (length = %0d) ---", 
            ch, data_out, length_out);

        @(posedge clk); #1;
        cpu_addr = {ch, REG_RX_READ};
        cpu_read = 1'b1;
        @(posedge clk); #1;
        cpu_read = 1'b0;
        
        timeout = 0;
        while (!cpu_read_valid && timeout < 10) begin
            @(posedge clk); #1;
            timeout = timeout + 1;
        end

        if (!cpu_read_valid) begin
            $display("[FAIL] cpu_read_valid khong len sau khi CPU read");
            fail_count = fail_count + 1;
        end

        else begin
            if (data_out === cpu_read_data) begin
                $display("[PASS] cpu_read_data = 0x%08h (expected = 0x%08h)",
                    cpu_read_data, data_out);
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] cpu_read_data = 0x%08h (expected = 0x%08h)",
                    cpu_read_data, data_out);
                fail_count = fail_count + 1;
            end

            if (cpu_read_length === length_out) begin
                $display("[PASS] cpu_read_length = %0d (expected = %0d)",
                    cpu_read_length, length_out);
                pass_count = pass_count + 1;
            end
            else begin
                $display("[FAIL] cpu_read_length = %0d (expected = %0d)",
                    cpu_read_length, length_out);
                fail_count = fail_count + 1;
            end
        end
    end
endtask

// ===========================================================================
// TASK: Phat 1 UART frame qua rxd[ch]
// ===========================================================================
task automatic send_uart_frame;
    input [CHANNEL_WIDTH-1:0] ch;
    input [7:0] data;
    input       p_en;
    input       p_type;
    input [1:0] s_bits;

    integer t;
    reg par_bit;
    begin
        $display ("--- Phat 1 UART frame qua rxd[CH%0d] : 0x%02h ---", 
            ch, data);

        rxd[ch] = 1'b0;
        wait_dut_ticks(ch, 16);

        for (t = 0; t < DATA_BITS; t = t + 1) begin
            rxd[ch] = data[t];
            wait_dut_ticks(ch, 16);
        end

        if (p_en) begin
            par_bit = calc_parity(data, p_type);
            rxd[ch] = par_bit;
            wait_dut_ticks(ch, 16);
        end

        rxd[ch] = 1'b1;
        if (s_bits == 2'b10) wait_dut_ticks(ch, 32);
        else wait_dut_ticks(ch, 16);
    end
endtask

// ===========================================================================
// TASK: CPU ghi 1 word vao TX FIFO cho 1 channel
// ===========================================================================
task automatic cpu_write_tx;
    input [CHANNEL_WIDTH-1:0] ch;
    input [31:0] data;
    input [2:0]  length;
    begin
        $display("--- CPU ghi 1 word vao TX CH%0d : 0x%08h (length = %0d) ---", 
            ch, data, length);

        @(posedge clk); #1;
        cpu_addr         = {ch, REG_TX_WRITE};
        cpu_write_data   = data;
        cpu_write_length = length;
        cpu_write        = 1'b1;
        @(posedge clk); #1;
        cpu_write        = 1'b0;
    end
endtask

// ===========================================================================
// TASK: Kiem tra 1 UART frame tren txd[ch]
// ===========================================================================
task automatic check_tx_frame;
    input [CHANNEL_WIDTH-1:0] ch;
    input [7:0] exp_data;
    input       exp_p_en;
    input       exp_p_type;
    input [1:0] exp_s_bits;

    integer t;
    reg start_ok, data_ok, parity_ok, stop_ok;
    reg par_bit;
    reg [7:0] received;
    begin
        start_ok  = 1'b0;
        data_ok   = 1'b0;
        parity_ok = 1'b0;
        stop_ok   = 1'b0;
        received  = 8'd0;

        while (txd[ch] != 1'b0) @(posedge clk);
        wait_dut_ticks(ch, 8);
        if (txd[ch] == 1'b0) start_ok = 1'b1;

        for (t = 0; t < DATA_BITS; t = t + 1) begin
            wait_dut_ticks(ch, 16);
            received[t] = txd[ch];
        end
        if (received === exp_data) data_ok = 1'b1;

        if (exp_p_en) begin
            wait_dut_ticks(ch, 16);
            par_bit = calc_parity(exp_data, exp_p_type);
            if (txd[ch] == par_bit) parity_ok = 1'b1;
        end
        else parity_ok = 1'b1;

        if (exp_s_bits == 2'b10) begin
            wait_dut_ticks(ch, 16);
            if (txd[ch] == 1'b1) begin
                wait_dut_ticks(ch, 16);
                if (txd[ch] == 1'b1) stop_ok = 1'b1;
            end
        end
        else begin
            wait_dut_ticks(ch, 16);
            if (txd[ch] == 1'b1) stop_ok = 1'b1;
        end
        wait_dut_ticks(ch, 8);

        if (start_ok) begin
            $display("[PASS] CH%0d 0x%02h: start bit dung", ch, exp_data);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d 0x%02h: start bit sai", ch, exp_data);
            fail_count = fail_count + 1;
        end

        if (data_ok) begin
            $display("[PASS] CH%0d 0x%02h: data bits dung (received = 0x%02h)", 
                ch, exp_data, received);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d 0x%02h: data bits sai (received = 0x%02h)", 
                ch, exp_data, received);
            fail_count = fail_count + 1;
        end

        if (exp_p_en) begin
            if (parity_ok) begin
                $display("[PASS] CH%0d 0x%02h: parity bit dung", 
                    ch, exp_data);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] CH%0d 0x%02h: parity bit sai", 
                    ch, exp_data);
                fail_count = fail_count + 1;
            end
        end

        if (stop_ok) begin
            $display("[PASS] CH%0d 0x%02h: stop bit(s) dung", 
                ch, exp_data);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d 0x%02h: stop bit(s) sai", 
                ch, exp_data);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra rx_reg32_overtime_interrupt
// ===========================================================================
task automatic wait_rx_reg32_overtime;
    input [CHANNEL_WIDTH-1:0] ch;
    integer cnt;
    reg got;

    begin
        got = 1'b0; 
        cnt = 0;

        while (!got && cnt < REG32_OVERTIME_TIMEOUT) begin
            @(posedge clk); #1;
            if (baud16_en[ch]) begin          
                cnt = cnt + 1;
                @(posedge clk); #1;
                if (rx_reg32_overtime_interrupt[ch]) got = 1'b1;
            end
        end

        if (got) begin
            $display("[PASS] CH%0d: rx_reg32_overtime_interrupt phat sau REG32_OVERTIME_TIMEOUT", ch);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: rx_reg32_overtime_interrupt khong phat sau REG32_OVERTIME_TIMEOUT", ch);
            fail_count = fail_count + 1;
        end

        @(posedge clk); #1;
        if (!rx_reg32_overtime_interrupt[ch]) begin
            $display("[PASS] CH%0d: rx_reg32_overtime_interrupt phat dung 1 clk", ch);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: rx_reg32_overtime_interrupt phat sai", ch);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra rx_fifo_overtime_interrupt
// ===========================================================================
task automatic wait_rx_fifo_overtime;
    input [CHANNEL_WIDTH-1:0] ch;
    integer cnt;
    reg got;
    begin
        got = 1'b0; cnt = 0;
        while (!got && cnt < FIFO_OVERTIME_TIMEOUT) begin
            @(posedge clk); #1;
            if (baud16_en[ch]) begin          
                cnt = cnt + 1;
                @(posedge clk); #1;
                if (rx_fifo_overtime_interrupt[ch]) got = 1'b1;
            end
        end

        if (got) begin
            $display("[PASS] CH%0d: rx_fifo_overtime_interrupt phat sau FIFO_OVERTIME_TIMEOUT", ch);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: rx_fifo_overtime_interrupt khong phat sau FIFO_OVERTIME_TIMEOUT", ch);
            fail_count = fail_count + 1;
        end

        @(posedge clk); #1;
        if (!rx_fifo_overtime_interrupt[ch]) begin
            $display("[PASS] CH%0d: rx_fifo_overtime_interrupt phat dung 1 clk", ch);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: rx_fifo_overtime_interrupt phat sai (> 1 clk)", ch);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// MONITOR: Bat pulse threshold_interrupt cua tung channel (TX va RX)
// ===========================================================================
reg [NUM_CHANNELS-1:0] tx_threshold_seen;
reg [NUM_CHANNELS-1:0] tx_threshold_seen_low;
reg [NUM_CHANNELS-1:0] tx_threshold_prev;
 
reg [NUM_CHANNELS-1:0] rx_threshold_seen;
reg [NUM_CHANNELS-1:0] rx_threshold_seen_low;
reg [NUM_CHANNELS-1:0] rx_threshold_prev;
 
always @(posedge clk) begin : threshold_monitor
    integer m;
    for (m = 0; m < NUM_CHANNELS; m = m + 1) begin
        tx_threshold_prev[m] <= tx_threshold_interrupt[m];
        rx_threshold_prev[m] <= rx_threshold_interrupt[m];
 
        if (tx_threshold_interrupt[m])
            tx_threshold_seen[m] = 1'b1;
        if (tx_threshold_prev[m] && !tx_threshold_interrupt[m])
            tx_threshold_seen_low[m] = 1'b1;
 
        if (rx_threshold_interrupt[m])
            rx_threshold_seen[m] = 1'b1;
        if (rx_threshold_prev[m] && !rx_threshold_interrupt[m])
            rx_threshold_seen_low[m] = 1'b1;
    end
end

// ===========================================================================
// TASK: Kiem tra rx_threshold_interrupt cua 1 channel
// ===========================================================================
task automatic wait_rx_threshold;
    input [CHANNEL_WIDTH-1:0] ch;
    integer cnt;
    reg     got;

    begin
        got = 1'b0;
        cnt = 0;
        while (!got && (cnt < 20)) begin
            @(posedge clk); #1;
            cnt = cnt + 1;
            if (rx_threshold_seen[ch]) got = 1'b1;
        end

        if (rx_threshold_seen[ch]) begin
            $display("[PASS] CH%0d: rx_threshold_interrupt phat (FIFO_THRESHOLD = %0d)", 
                ch, FIFO_THRESHOLD);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: rx_threshold_interrupt khong phat", ch);
            fail_count = fail_count + 1;
        end

        if (rx_threshold_seen_low[ch]) begin
            $display("[PASS] CH%0d: rx_threshold_interrupt phat dung 1 clk", ch);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: rx_threshold_interrupt phat sai (>1 clk)", ch);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// TASK: Kiem tra tx_threshold_interrupt cua 1 channel
// ===========================================================================
task automatic wait_tx_threshold;
    input [CHANNEL_WIDTH-1:0] ch;
    integer cnt;
    reg     got;
    begin
        got = 1'b0;
        cnt = 0;

        while (!got && (cnt < 20)) begin
            @(posedge clk); #1;
            cnt = cnt + 1;
            if (tx_threshold_seen[ch]) got = 1'b1;
        end

        if (tx_threshold_seen[ch]) begin
            $display("[PASS] CH%0d: tx_threshold_interrupt phat (FIFO_THRESHOLD = %0d)", 
                ch, FIFO_THRESHOLD);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: tx_threshold_interrupt khong phat", ch);
            fail_count = fail_count + 1;
        end

        if (tx_threshold_seen_low[ch]) begin
            $display("[PASS] CH%0d: tx_threshold_interrupt phat dung 1 clk", ch);
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] CH%0d: tx_threshold_interrupt phat sai (>1 clk)", ch);
            fail_count = fail_count + 1;
        end
    end
endtask

// ===========================================================================
// LOOPBACK: Noi txd cua 1 channel TX vao rxd cua 1 channel RX khac
// ===========================================================================
reg loopback_en;
reg [CHANNEL_WIDTH-1:0] loopback_tx_ch;
reg [CHANNEL_WIDTH-1:0] loopback_rx_ch;

always @(posedge clk) begin
    if (loopback_en) 
        rxd[loopback_rx_ch] <= txd[loopback_tx_ch];
end

task start_loopback;
    input [CHANNEL_WIDTH-1:0] tx_ch;
    input [CHANNEL_WIDTH-1:0] rx_ch;
    begin
        loopback_tx_ch = tx_ch;
        loopback_rx_ch = rx_ch;
        loopback_en    = 1'b1;
    end
endtask

task stop_loopback;
    begin
        loopback_en = 1'b0;
    end
endtask

// ===========================================================================
// MAIN TEST
// ===========================================================================
initial begin
    $dumpfile("CPU_Interface_TB.vcd");
    $dumpvars(0, CPU_Interface_TB);

    rst_n                   = 1'b0;
    cpu_write               = 1'b0;
    cpu_read                = 1'b0;
    cpu_addr                = 7'd0;
    cpu_write_data          = 32'd0;
    cpu_write_length        = 3'd0;
    cpu_baud_select         = 3'd0;
    rxd                     = {NUM_CHANNELS{1'b1}};
    cpu_config_parity_en    = 1'b0;
    cpu_config_parity_type  = 1'b0;
    cpu_config_stop_bits    = 2'b01;

    pass_count              = 0;
    fail_count              = 0;
    loopback_en             = 1'b0;

    repeat(10) @(posedge clk); #1;
    rst_n = 1'b1;

    // ======================================================================
    // TC1: CPU ghi baud rate cho TX CH0
    // ======================================================================
    $display("\n=== TC1: CPU ghi baud rate cho TX CH0 ===\n");

    cpu_write_baud(4'd0, 3'd4); 
    cpu_write_config(4'd0, 1'b0, 1'b0, 2'b01); 
    cpu_write_tx(4'd0, 32'hDEADBEEF, 3'd4);

    check_tx_frame(4'd0, 8'hEF, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hBE, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hAD, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd0, 8'hDE, 1'b0, 1'b0, 2'b01);

    // ======================================================================
    // TC2: CPU config parity even, 2 stop bit cho TX CH1
    // ======================================================================
    $display("\n=== TC2: CPU config parity even, 2 stop bit cho TX CH1 ===\n");

    cpu_write_baud(4'd1, 3'd4); 
    cpu_write_config(4'd1, 1'b1, 1'b0, 2'b10);
    cpu_write_tx(4'd1, 32'h00006FA5, 3'd2);

    check_tx_frame(4'd1, 8'hA5, 1'b1, 1'b0, 2'b10);
    check_tx_frame(4'd1, 8'h6F, 1'b1, 1'b0, 2'b10);

    // ======================================================================
    // TC3: CPU ghi baud rate cho RX CH2
    // ======================================================================
    $display("\n=== TC3: CPU ghi baud rate cho RX CH2 ===\n");

    cpu_write_baud(4'd2, 3'd4);
    cpu_write_config(4'd2, 1'b0, 1'b0, 2'b01); 
    send_uart_frame(4'd2, 8'hDD, 1'b0, 1'b0, 2'b01);
    send_uart_frame(4'd2, 8'hCC, 1'b0, 1'b0, 2'b01);

    wait_rx_reg32_overtime(4'd2);
    cpu_read_rx(4'd2, 32'h0000CCDD, 3'd2);

    // ======================================================================
    // TC4: CPU config parity old, 1 stop bit cho RX CH3
    // ======================================================================
    $display("\n=== TC4: CPU config parity old, 1 stop bit cho RX CH3 ===\n");

    cpu_write_baud(4'd3, 3'd4);
    cpu_write_config(4'd3, 1'b1, 1'b1, 2'b01);
    send_uart_frame(4'd3, 8'hAA, 1'b1, 1'b1, 2'b01);
    send_uart_frame(4'd3, 8'hBB, 1'b1, 1'b1, 2'b01);

    wait_rx_reg32_overtime(4'd3);
    cpu_read_rx(4'd3, 32'h0000BBAA, 3'd2);
    
    // =======================================================================
    // TC5: Kiem tra 4 channel chay song song (CH4,CH5 TX - CH6,CH7 RX)
    // =======================================================================
    $display("\n=== TC5: Kiem tra 4 channel chay song song (CH4,CH5 TX - CH6,CH7 RX) ===\n");

    cpu_write_baud(4'd4, 3'd4);
    cpu_write_config(4'd4, 1'b0, 1'b0, 2'b01);

    cpu_write_baud(4'd5, 3'd4);
    cpu_write_config(4'd5, 1'b1, 1'b0, 2'b10);

    cpu_write_baud(4'd6, 3'd4);
    cpu_write_config(4'd6, 1'b0, 1'b0, 2'b01);

    cpu_write_baud(4'd7, 3'd4);
    cpu_write_config(4'd7, 1'b1, 1'b1, 2'b01);

    cpu_write_tx(4'd4, 32'h000000A1, 3'd1);
    cpu_write_tx(4'd5, 32'h000000B2, 3'd1);

    fork
        check_tx_frame(4'd4, 8'hA1, 1'b0, 1'b0, 2'b01);
        check_tx_frame(4'd5, 8'hB2, 1'b1, 1'b0, 2'b10);
        send_uart_frame(4'd6, 8'hC3, 1'b0, 1'b0, 2'b01);
        send_uart_frame(4'd7, 8'hD4, 1'b1, 1'b1, 2'b01);
    join

    fork
        wait_rx_reg32_overtime(4'd6);
        wait_rx_reg32_overtime(4'd7);
    join
    cpu_read_rx(4'd6, 32'h000000C3, 3'd1);
    cpu_read_rx(4'd7, 32'h000000D4, 3'd1);

    // =======================================================================
    // TC6: CH8 gui data qua CH9 (loopback txd[8] -> rxd[9])
    // =======================================================================
    $display("\n=== TC6: CH8 gui data qua CH9 ===\n");

    cpu_write_baud(4'd8, 3'd4);
    cpu_write_config(4'd8, 1'b1, 1'b0, 2'b01);

    cpu_write_baud(4'd9, 3'd4);
    cpu_write_config(4'd9, 1'b1, 1'b0, 2'b01);

    start_loopback(4'd8, 4'd9);

    cpu_write_tx(4'd8, 32'h0000007E, 3'd1);
    check_tx_frame(4'd8, 8'h7E, 1'b1, 1'b0, 2'b01);

    wait_rx_reg32_overtime(4'd9);
    cpu_read_rx(4'd9, 32'h0000007E, 3'd1);

    stop_loopback();
    rxd[9] = 1'b1; 

    // =======================================================================
    // TC7: Kiem tra RX threshold_interrupt (CH10)
    // =======================================================================
    $display("\n=== TC7: Kiem tra RX threshold_interrupt (CH10) ===\n");

    cpu_write_baud(4'd10, 3'd4);
    cpu_write_config(4'd10, 1'b0, 1'b0, 2'b01);

    begin : write_full_fifo_rx
        integer i7;
        for (i7 = 0; i7 < FIFO_THRESHOLD; i7 = i7 + 1) begin
            send_uart_frame(4'd10, 8'hA0 + i7[7:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(4'd10, 8'hB0 + i7[7:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(4'd10, 8'hC0 + i7[7:0], 1'b0, 1'b0, 2'b01);
            send_uart_frame(4'd10, 8'hD0 + i7[7:0], 1'b0, 1'b0, 2'b01);
        end
    end

    wait_rx_threshold(4'd10);
    cpu_ack_and_check_irq(4'd10, RX_THRESHOLD);

    begin : read_full_fifo_rx
        integer j7;
        for (j7 = 0; j7 < FIFO_THRESHOLD; j7 = j7 + 1)
            cpu_read_rx(4'd10, {8'hD0+j7[7:0], 8'hC0+j7[7:0], 
                                8'hB0+j7[7:0], 8'hA0+j7[7:0]}, 
                                3'd4);
    end

    // =======================================================================
    // TC8: Kiem tra RX fifo_overtime_interrupt (CH11)
    // =======================================================================
    $display("\n=== TC8: Kiem tra RX fifo_overtime_interrupt (CH11) ===\n");

    cpu_write_baud(4'd11, 3'd4);
    cpu_write_config(4'd11, 1'b0, 1'b0, 2'b01);

    send_uart_frame(4'd11, 8'hAA, 1'b0, 1'b0, 2'b01);
    send_uart_frame(4'd11, 8'hBB, 1'b0, 1'b0, 2'b01);
    send_uart_frame(4'd11, 8'hCC, 1'b0, 1'b0, 2'b01);
    send_uart_frame(4'd11, 8'hDD, 1'b0, 1'b0, 2'b01);

    wait_rx_fifo_overtime(4'd11);
    cpu_ack_and_check_irq(4'd11, RX_FIFO_OVERTIME);
    cpu_read_rx(4'd11, 32'hDDCCBBAA, 3'd4);

    // =======================================================================
    // TC9: Kiem tra TX threshold_interrupt (CH12)
    // =======================================================================
    $display("\n=== TC9: Kiem tra TX threshold_interrupt (CH12) ===\n");

    cpu_write_baud(4'd12, 3'd4);
    cpu_write_config(4'd12, 1'b0, 1'b0, 2'b01);

    begin : write_fifo_tx
        integer i9;
        for (i9 = 0; i9 < FIFO_THRESHOLD + 1; i9 = i9 + 1)
            cpu_write_tx(4'd12, {24'h123400, i9[7:0]}, 3'd4);
    end

    check_tx_frame(4'd12, 8'h00, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd12, 8'h00, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd12, 8'h34, 1'b0, 1'b0, 2'b01);
    check_tx_frame(4'd12, 8'h12, 1'b0, 1'b0, 2'b01);

    wait_tx_threshold(4'd12);
    cpu_ack_and_check_irq(4'd12, TX_THRESHOLD);

    begin : read_fifo_tx
        integer j9;
        for (j9 = 1; j9 < FIFO_THRESHOLD + 1; j9 = j9 + 1) begin
            check_tx_frame(4'd12, j9[7:0], 1'b0, 1'b0, 2'b01);
            check_tx_frame(4'd12, 8'h00, 1'b0, 1'b0, 2'b01);
            check_tx_frame(4'd12, 8'h34, 1'b0, 1'b0, 2'b01);
            check_tx_frame(4'd12, 8'h12, 1'b0, 1'b0, 2'b01);
        end
    end
 
    // -------------------------------------------------------------------
    // TC10: Kiem tra Parity error — config even, gui odd (CH13)
    // -------------------------------------------------------------------
    $display("--- TC10: Kiem tra Parity error — config even, gui odd (CH13) ---");

    cpu_write_baud(4'd13, 3'd4);
    cpu_write_config(4'd13, 1'b1, 1'b0, 2'b01);
 
    begin : send_parity_err
        integer t10;
        //Start bit
        rxd[13] = 1'b0;
        wait_dut_ticks(13, 16);
        // Data bits 0xB3
        for (t10 = 0; t10 < DATA_BITS; t10 = t10 + 1) begin
            rxd[13] = 8'hB3 >> t10 & 1'b1;
            wait_dut_ticks(13, 16);
        end
        // Parity bit sai
        rxd[13] = calc_parity(8'hB3, 1'b1);
        wait_dut_ticks(13, 16);
        // Stop bit
        rxd[13] = 1'b1;
        wait_dut_ticks(13, 16);
    end
 
    if (parity_err[13] == 1'b1) begin
        $display("[PASS] CH13: parity_err = 1 khi parity sai");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] CH13: parity_err = 0 khi parity sai (expected = 1)");
        fail_count = fail_count + 1;
    end
 
    // -------------------------------------------------------------------
    // TC11: Kiem tra Frame error — stop bit sai (0 thay vi 1) (CH14)
    // -------------------------------------------------------------------
    $display("--- TC11: Kiem tra Frame error — stop bit sai (0 thay vi 1) (CH14) ---");

    cpu_write_baud(4'd14, 3'd4);
    cpu_write_config(4'd14, 1'b0, 1'b0, 2'b10);
 
    begin : send_frame_err
        integer t11;
        //Start bit
        rxd[14] = 1'b0;
        wait_dut_ticks(14, 16);
        // Data bits 0xE6
        for (t11 = 0; t11 < DATA_BITS; t11 = t11 + 1) begin
            rxd[14] = 8'hE6 >> t11 & 1'b1;
            wait_dut_ticks(14, 16);
        end
        // Stop bit sai
        rxd[14] = 1'b0;
        wait_dut_ticks(14, 16);
        rxd[14] = 1'b1;
        wait_dut_ticks(14, 16);
    end
 
    if (frame_err[14] == 1'b1) begin
        $display("[PASS] CH14: frame_err = 1 khi stop bit sai");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] CH14: frame_err = 0 khi stop bit sai (expected = 1)");
        fail_count = fail_count + 1;
    end
 
    // -------------------------------------------------------------------
    // TC12: Kiem tra False start bit (CH15)
    // -------------------------------------------------------------------
    $display("--- TC12: Kiem tra False start bit (CH15) ---");
    
    cpu_write_baud(4'd15, 3'd4);
    cpu_write_config(4'd15, 1'b0, 1'b0, 2'b10);

    rxd[15] = 1'b0;
    wait_dut_ticks(15, 5);
    rxd[15] = 1'b1;
    wait_dut_ticks(15, 5);
 
    if (frame_err[15] == 1'b1) begin
        $display("[PASS] CH15: frame_err = 1 khi false start bit");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] CH15: frame_err = 0 khi false start bit (expected = 1)");
        fail_count = fail_count + 1;
    end

    // =======================================================================
    // TC13: Reset giua chung - clear toan bo trang thai
    // =======================================================================
    $display("\n=== TC13: Reset giua chung - clear toan bo trang thai ===\n");

    rst_n                   = 1'b0;
    cpu_write               = 1'b0;
    cpu_read                = 1'b0;
    cpu_addr                = 7'd0;
    cpu_write_data          = 32'd0;
    cpu_write_length        = 3'd0;
    cpu_baud_select         = 3'd0;
    rxd                     = {NUM_CHANNELS{1'b1}};
    cpu_config_parity_en    = 1'b0;
    cpu_config_parity_type  = 1'b0;
    cpu_config_stop_bits    = 2'b01;

    repeat(10) @(posedge clk); #1;
    rst_n = 1'b1;

    // txd phai = 1 (idle) tren tat ca channel
    if (txd == {NUM_CHANNELS{1'b1}}) begin
        $display("[PASS] Sau rst_n: txd = 16'hFFFF (tat ca channel idle)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: txd = 16'h%04h (expected = 16'hFFFF)", txd);
        fail_count = fail_count + 1;
    end

    // tx_busy phai = 0 tren tat ca channel
    if (tx_busy == {NUM_CHANNELS{1'b0}}) begin
        $display("[PASS] Sau rst_n: tx_busy = 0 (tat ca channel)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: tx_busy = 16'h%04h (expected = 0)", tx_busy);
        fail_count = fail_count + 1;
    end

    // frame_err phai = 0 tren tat ca channel
    if (frame_err == {NUM_CHANNELS{1'b0}}) begin
        $display("[PASS] Sau rst_n: frame_err = 0 (tat ca channel)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: frame_err = 16'h%04h (expected = 0)", frame_err);
        fail_count = fail_count + 1;
    end

    // parity_err phai = 0 tren tat ca channel
    if (parity_err == {NUM_CHANNELS{1'b0}}) begin
        $display("[PASS] Sau rst_n: parity_err = 0 (tat ca channel)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: parity_err = 16'h%04h (expected = 0)", parity_err);
        fail_count = fail_count + 1;
    end

    // interrupt_request phai = 0
    if (interrupt_request == 1'b0) begin
        $display("[PASS] Sau rst_n: interrupt_request = 0");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: interrupt_request = %0b (expected = 0)", interrupt_request);
        fail_count = fail_count + 1;
    end

    // interrupt_signal phai = 0
    if (interrupt_signal == 1'b0) begin
        $display("[PASS] Sau rst_n: interrupt_signal = 0");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: interrupt_signal = %0b (expected = 0)", interrupt_signal);
        fail_count = fail_count + 1;
    end

    // interrupt_type phai = INT_NULL
    if (interrupt_type == INT_NULL) begin
        $display("[PASS] Sau rst_n: interrupt_type = INT_NULL");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: interrupt_type = %0d (expected = INT_NULL)", interrupt_type);
        fail_count = fail_count + 1;
    end

    // interrupt_channel phai = 0
    if (interrupt_channel == {CHANNEL_WIDTH{1'b0}}) begin
        $display("[PASS] Sau rst_n: interrupt_channel = 0");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: interrupt_channel = %0d (expected = 0)", interrupt_channel);
        fail_count = fail_count + 1;
    end

    // cpu_read_valid phai = 0
    if (cpu_read_valid == 1'b0) begin
        $display("[PASS] Sau rst_n: cpu_read_valid = 0");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: cpu_read_valid = %0b (expected = 0)", cpu_read_valid);
        fail_count = fail_count + 1;
    end

    // rx_reg32_overtime_interrupt phai = 0 tren tat ca channel
    if (rx_reg32_overtime_interrupt == {NUM_CHANNELS{1'b0}}) begin
        $display("[PASS] Sau rst_n: rx_reg32_overtime_interrupt = 0 (tat ca channel)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: rx_reg32_overtime_interrupt = 16'h%04h (expected = 0)",
            rx_reg32_overtime_interrupt);
        fail_count = fail_count + 1;
    end

    // rx_fifo_overtime_interrupt phai = 0 tren tat ca channel
    if (rx_fifo_overtime_interrupt == {NUM_CHANNELS{1'b0}}) begin
        $display("[PASS] Sau rst_n: rx_fifo_overtime_interrupt = 0 (tat ca channel)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: rx_fifo_overtime_interrupt = 16'h%04h (expected = 0)",
            rx_fifo_overtime_interrupt);
        fail_count = fail_count + 1;
    end

    // rx_threshold_interrupt phai = 0 tren tat ca channel
    if (rx_threshold_interrupt == {NUM_CHANNELS{1'b0}}) begin
        $display("[PASS] Sau rst_n: rx_threshold_interrupt = 0 (tat ca channel)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: rx_threshold_interrupt = 16'h%04h (expected = 0)",
            rx_threshold_interrupt);
        fail_count = fail_count + 1;
    end

    // tx_threshold_interrupt phai = 0 tren tat ca channel
    if (tx_threshold_interrupt == {NUM_CHANNELS{1'b0}}) begin
        $display("[PASS] Sau rst_n: tx_threshold_interrupt = 0 (tat ca channel)");
        pass_count = pass_count + 1;
    end else begin
        $display("[FAIL] Sau rst_n: tx_threshold_interrupt = 16'h%04h (expected = 0)",
            tx_threshold_interrupt);
        fail_count = fail_count + 1;
    end

    // ======================================================================
    // SUMMARY
    // ======================================================================
    repeat(20) @(posedge clk);
    $display("\n========================================================");
    $display("  SIMULATION SUMMARY");
    $display("  PASS : %0d", pass_count);
    $display("  FAIL : %0d", fail_count);
    $display("  TOTAL: %0d", pass_count + fail_count);
    if (fail_count == 0)
        $display("  RESULT: ALL TESTS PASSED !!!");
    else
        $display("  RESULT: %0d TEST(S) FAILED - check waveform", fail_count);
    $display("========================================================");
    $finish;
end

endmodule
