`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/02/2026 02:48:54 PM
// Design Name: 
// Module Name: Receiving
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

module Receiving #(
    parameter DATA_BITS              = 8,
    parameter FIFO_DEPTH             = 16,
    parameter FIFO_DEPTH_WIDTH       = 4,
    parameter FIFO_THRESHOLD         = 16,
    parameter REG32_OVERTIME_TIMEOUT = 16 * 12 + 20,      // Doi max 12 bit
    parameter REG32_OVERTIME_WIDTH   = 8,
    parameter FIFO_OVERTIME_TIMEOUT  = 16 * 12 * 4 + 20,   // Doi max 1 word
    parameter FIFO_OVERTIME_WIDTH    = 10
)(
    input  wire         clk,
    input  wire         baud16_en,
    input  wire         rst_n,
    input  wire         rxd,
    input  wire         cpu_read,
    input  wire         parity_en,
    input  wire         parity_type,
    input  wire [1:0]   stop_bits,

    output wire [31:0]  cpu_data_out,
    output wire [2:0]   cpu_data_length_out,
    output wire         threshold_interrupt,
    output wire         reg32_overtime_interrupt,
    output wire         fifo_overtime_interrupt,
    output wire         frame_err,
    output wire         parity_err,
    output wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count
);

wire [7:0] rx_fifo_data;
wire       rx_fifo_write;

RX_Shift_Register #(
    .DATA_BITS   (DATA_BITS)
) rx_shift_reg (
    .clk         (clk),
    .baud16_en   (baud16_en),
    .rst_n       (rst_n),
    .rxd         (rxd),
    .parity_en   (parity_en),
    .parity_type (parity_type),
    .stop_bits   (stop_bits),

    .fifo_data   (rx_fifo_data),
    .fifo_write  (rx_fifo_write),
    .frame_err   (frame_err),
    .parity_err  (parity_err)
);

Receiving_FIFOS #(
    .FIFO_DEPTH             (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH       (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD         (FIFO_THRESHOLD),
    .REG32_OVERTIME_TIMEOUT (REG32_OVERTIME_TIMEOUT),
    .REG32_OVERTIME_WIDTH   (REG32_OVERTIME_WIDTH),
    .FIFO_OVERTIME_TIMEOUT  (FIFO_OVERTIME_TIMEOUT),
    .FIFO_OVERTIME_WIDTH    (FIFO_OVERTIME_WIDTH)
) receiving_fifos (
    .clk                      (clk),
    .rst_n                    (rst_n),
    .baud16_en                (baud16_en),
    .fifo_data                (rx_fifo_data),
    .fifo_en                  (rx_fifo_write),
    .cpu_read                 (cpu_read),

    .cpu_data_out             (cpu_data_out),
    .cpu_data_length_out      (cpu_data_length_out),
    .threshold_interrupt      (threshold_interrupt),
    .reg32_overtime_interrupt (reg32_overtime_interrupt),
    .fifo_overtime_interrupt  (fifo_overtime_interrupt),
    .fifo_total_count         (fifo_total_count)
);

endmodule
