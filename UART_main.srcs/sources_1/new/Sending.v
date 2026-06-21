`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/02/2026 02:48:54 PM
// Design Name: 
// Module Name: Sending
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

module Sending #(
    parameter DATA_BITS         = 8,
    parameter FIFO_DEPTH        = 64,
    parameter FIFO_DEPTH_WIDTH  = 6,
    parameter FIFO_THRESHOLD    = 16
)(
    input  wire         clk,            
    input  wire         baud16_en,     
    input  wire         rst_n,        
    input  wire [31:0]  cpu_data_in,      
    input  wire [2:0]   cpu_data_length,  
    input  wire         cpu_write, 
    input  wire         parity_en,
    input  wire         parity_type,   
    input  wire [1:0]   stop_bits,   

    output wire         txd,
    output wire         tx_busy,         
    output wire         threshold_interrupt,          
    output wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count 
);

wire [7:0] tx_fifo_data;   
wire       tx_fifo_valid;  
wire       tx_sr_read;  

Sending_FIFOS #(
    .FIFO_DEPTH         (FIFO_DEPTH),
    .FIFO_DEPTH_WIDTH   (FIFO_DEPTH_WIDTH),
    .FIFO_THRESHOLD     (FIFO_THRESHOLD)
) sending_fifos (
    .clk                 (clk),
    .rst_n               (rst_n),
    .cpu_data_in         (cpu_data_in),
    .cpu_data_length     (cpu_data_length),
    .cpu_write           (cpu_write),
    .sr_read             (tx_sr_read),

    .fifo_data           (tx_fifo_data),
    .fifo_valid          (tx_fifo_valid),
    .threshold_interrupt (threshold_interrupt),
    .fifo_total_count    (fifo_total_count)
);

TX_Shift_Register #(
    .DATA_BITS   (DATA_BITS)
) tx_shift_reg (
    .clk         (clk),
    .baud16_en  (baud16_en),
    .rst_n       (rst_n),
    .fifo_data   (tx_fifo_data),
    .fifo_valid  (tx_fifo_valid),
    .parity_en   (parity_en),
    .parity_type (parity_type),
    .stop_bits   (stop_bits),
    
    .sr_read     (tx_sr_read),
    .txd         (txd),
    .tx_busy     (tx_busy)
);

endmodule
