`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:53:04 PM
// Design Name: 
// Module Name: CPU_Interface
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

module CPU_Interface #(
    parameter CLK_FREQ               = 50_000_000,
    parameter NUM_CHANNELS           = 16,
    parameter CHANNEL_WIDTH          = 4,
    parameter DATA_BITS              = 8,
    parameter FIFO_DEPTH             = 64,
    parameter FIFO_DEPTH_WIDTH       = 6,
    parameter FIFO_THRESHOLD         = 16,
    parameter REG32_OVERTIME_TIMEOUT = 16 * 12 + 20,       // Doi max 12 bit
    parameter REG32_OVERTIME_WIDTH   = 8,
    parameter FIFO_OVERTIME_TIMEOUT  = 16 * 12 * 4 + 20,   // Doi max 1 word
    parameter FIFO_OVERTIME_WIDTH    = 10,
    parameter IC_FIFO_DEPTH          = 16,
    parameter IC_FIFO_WIDTH          = 3
)(
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     cpu_write,
    input  wire                     cpu_read,
    input  wire [6:0]               cpu_addr,
    input  wire [31:0]              cpu_write_data,
    input  wire [2:0]               cpu_write_length,
    input  wire [2:0]               cpu_baud_select,
    input  wire [NUM_CHANNELS-1:0]  rxd,
    input  wire                     cpu_config_parity_en,
    input  wire                     cpu_config_parity_type,
    input  wire [1:0]               cpu_config_stop_bits,

    output reg  [31:0]              cpu_read_data,
    output reg  [2:0]               cpu_read_length,
    output reg                      cpu_read_valid,
    output wire                     interrupt_request,
    output wire [NUM_CHANNELS-1:0]  txd,
    output wire [NUM_CHANNELS-1:0]  frame_err,
    output wire [NUM_CHANNELS-1:0]  parity_err,

    output wire                         interrupt_signal,
    output wire [1:0]                   interrupt_type,
    output wire [CHANNEL_WIDTH-1:0]     interrupt_channel,
    output wire [NUM_CHANNELS-1:0]      baud16_en,
    output wire [NUM_CHANNELS-1:0]      tx_busy,
    output wire [NUM_CHANNELS-1:0]      tx_threshold_interrupt,
    output wire [NUM_CHANNELS-1:0]      rx_threshold_interrupt,
    output wire [NUM_CHANNELS-1:0]      rx_reg32_overtime_interrupt,
    output wire [NUM_CHANNELS-1:0]      rx_fifo_overtime_interrupt
);

localparam REG_TX_WRITE = 3'h0;
localparam REG_RX_READ  = 3'h1;
localparam REG_BAUD     = 3'h2;
localparam REG_IC_ACK   = 3'h3;
localparam REG_CONFIG   = 3'h4;

wire [CHANNEL_WIDTH-1:0]    select_channel  = cpu_addr[6:3];
wire [2:0]                  select_reg      = cpu_addr[2:0];
wire [31:0] rx_data_out        [0:NUM_CHANNELS-1];
wire [2:0]  rx_data_length_out [0:NUM_CHANNELS-1];

wire cpu_ack = cpu_write && (select_reg == REG_IC_ACK);

wire [CHANNEL_WIDTH-1:0]    cpu_baud_channel = select_channel;
wire cpu_baud_write = cpu_write && (select_reg == REG_BAUD)
                      && (select_channel < NUM_CHANNELS);

wire [NUM_CHANNELS-1:0] tx_threshold_int;
wire [NUM_CHANNELS-1:0] rx_threshold_int;
wire [NUM_CHANNELS-1:0] rx_reg32_overtime_int;
wire [NUM_CHANNELS-1:0] rx_fifo_overtime_int;
wire [FIFO_DEPTH_WIDTH+2:0] tx_fifo_total_count [NUM_CHANNELS-1:0];
wire [FIFO_DEPTH_WIDTH+2:0] rx_fifo_total_count [NUM_CHANNELS-1:0];

reg [3:0] channel_config [0:NUM_CHANNELS-1];

reg interrupt_request_r;
reg [NUM_CHANNELS-1:0] channel_tx_write;
reg [NUM_CHANNELS-1:0] channel_rx_read;

assign tx_threshold_interrupt      = tx_threshold_int;
assign rx_threshold_interrupt      = rx_threshold_int;
assign rx_reg32_overtime_interrupt = rx_reg32_overtime_int;
assign rx_fifo_overtime_interrupt  = rx_fifo_overtime_int;

integer cfg_k;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        for (cfg_k = 0; cfg_k < NUM_CHANNELS; cfg_k = cfg_k + 1)
            channel_config[cfg_k] <= 4'b0100;
    else if (cpu_write && (select_reg == REG_CONFIG)
             && (select_channel < NUM_CHANNELS))
        channel_config[select_channel] <= { cpu_config_stop_bits,
                                            cpu_config_parity_type,
                                            cpu_config_parity_en };
end

always @(*) begin
    channel_tx_write = {NUM_CHANNELS{1'b0}};
    channel_rx_read  = {NUM_CHANNELS{1'b0}};
    if (select_channel < NUM_CHANNELS) begin
        if (cpu_write && (select_reg == REG_TX_WRITE))
            channel_tx_write[select_channel] = 1'b1;
        if (cpu_read  && (select_reg == REG_RX_READ))
            channel_rx_read [select_channel] = 1'b1;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        interrupt_request_r <= 1'b0;
    else begin
        if (interrupt_signal) interrupt_request_r <= 1'b1;
        else if (cpu_ack)     interrupt_request_r <= 1'b0;
    end
end
assign interrupt_request = interrupt_request_r;

reg rx_read_valid_prev;
reg [CHANNEL_WIDTH-1:0] rx_read_ch_prev; 
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rx_read_valid_prev <= 1'b0;
        rx_read_ch_prev    <= {CHANNEL_WIDTH{1'b0}};
    end
    else begin
        rx_read_valid_prev <= 1'b0;
        rx_read_ch_prev    <= {CHANNEL_WIDTH{1'b0}};

        if (cpu_read && (select_reg == REG_RX_READ)
            && (select_channel < NUM_CHANNELS)) begin
            rx_read_valid_prev <= 1'b1;
            rx_read_ch_prev    <= select_channel;
        end
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        cpu_read_data   <= 32'd0;
        cpu_read_length <= 3'd0;
        cpu_read_valid  <= 1'b0;
    end
    else begin
        cpu_read_valid <= 1'b0;
        if (rx_read_valid_prev) begin
            cpu_read_data   <= rx_data_out[rx_read_ch_prev];
            cpu_read_length <= rx_data_length_out[rx_read_ch_prev];
            cpu_read_valid  <= 1'b1;
        end
    end
end

Baud_Rate_Generator #(
    .CLK_FREQ      (CLK_FREQ),
    .NUM_CHANNELS  (NUM_CHANNELS),
    .CHANNEL_WIDTH (CHANNEL_WIDTH)
) u_brg (
    .clk              (clk),
    .rst_n            (rst_n),
    .cpu_baud_write   (cpu_baud_write),
    .cpu_baud_select  (cpu_baud_select),
    .cpu_baud_channel (cpu_baud_channel),
    .baud16_en        (baud16_en)
);

Interrupt_Controller #(
    .NUM_CHANNELS  (NUM_CHANNELS),
    .CHANNEL_WIDTH (CHANNEL_WIDTH),
    .IC_FIFO_DEPTH (IC_FIFO_DEPTH),
    .IC_FIFO_WIDTH (IC_FIFO_WIDTH)
) u_ic (
    .clk                         (clk),
    .rst_n                       (rst_n),
    .cpu_ack                     (cpu_ack),
    .rx_threshold_interrupt      (rx_threshold_int),
    .rx_fifo_overtime_interrupt  (rx_fifo_overtime_int),
    .tx_threshold_interrupt      (tx_threshold_int),
    .interrupt_signal            (interrupt_signal),
    .interrupt_type              (interrupt_type),
    .interrupt_channel           (interrupt_channel)
);

genvar channel;
generate
    for (channel = 0; channel < NUM_CHANNELS; channel = channel + 1)
        begin : generator_channel

            Sending #(
                .DATA_BITS        (DATA_BITS),
                .FIFO_DEPTH       (FIFO_DEPTH),
                .FIFO_DEPTH_WIDTH (FIFO_DEPTH_WIDTH),
                .FIFO_THRESHOLD   (FIFO_THRESHOLD)
            ) sending (
                .clk              (clk),
                .baud16_en        (baud16_en[channel]),
                .rst_n            (rst_n),
                .cpu_data_in      (cpu_write_data),
                .cpu_data_length  (cpu_write_length),
                .cpu_write        (channel_tx_write[channel]),
                .parity_en        (channel_config[channel][0]),
                .parity_type      (channel_config[channel][1]),
                .stop_bits        (channel_config[channel][3:2]),

                .txd              (txd[channel]),
                .tx_busy          (tx_busy[channel]),
                .threshold_interrupt (tx_threshold_int[channel]),
                .fifo_total_count    (tx_fifo_total_count[channel])
            );

            Receiving #(
                .DATA_BITS              (DATA_BITS),
                .FIFO_DEPTH             (FIFO_DEPTH),
                .FIFO_DEPTH_WIDTH       (FIFO_DEPTH_WIDTH),
                .FIFO_THRESHOLD         (FIFO_THRESHOLD),
                .REG32_OVERTIME_TIMEOUT (REG32_OVERTIME_TIMEOUT),
                .REG32_OVERTIME_WIDTH   (REG32_OVERTIME_WIDTH),
                .FIFO_OVERTIME_TIMEOUT  (FIFO_OVERTIME_TIMEOUT),
                .FIFO_OVERTIME_WIDTH    (FIFO_OVERTIME_WIDTH)
            ) receiving (
                .clk                      (clk),
                .baud16_en                (baud16_en[channel]),
                .rst_n                    (rst_n),
                .rxd                      (rxd[channel]),
                .cpu_read                 (channel_rx_read[channel]),
                .parity_en                (channel_config[channel][0]),
                .parity_type              (channel_config[channel][1]),
                .stop_bits                (channel_config[channel][3:2]),

                .cpu_data_out             (rx_data_out[channel]),
                .cpu_data_length_out      (rx_data_length_out[channel]),
                .threshold_interrupt      (rx_threshold_int[channel]),
                .reg32_overtime_interrupt (rx_reg32_overtime_int[channel]),
                .fifo_overtime_interrupt  (rx_fifo_overtime_int[channel]),
                .frame_err                (frame_err[channel]),
                .parity_err               (parity_err[channel]),
                .fifo_total_count         (rx_fifo_total_count[channel])
            );

        end
endgenerate

endmodule
