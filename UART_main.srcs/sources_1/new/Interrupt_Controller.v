`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:53:04 PM
// Design Name: 
// Module Name: Interrupt_Controller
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

module Interrupt_Controller #(
    parameter NUM_CHANNELS  = 16,
    parameter CHANNEL_WIDTH = 4,
    parameter IC_FIFO_DEPTH = 16,       
    parameter IC_FIFO_WIDTH = 3         
)(
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     cpu_ack,
    input  wire [NUM_CHANNELS-1:0]  rx_threshold_interrupt,
    input  wire [NUM_CHANNELS-1:0]  rx_fifo_overtime_interrupt,
    input  wire [NUM_CHANNELS-1:0]  tx_threshold_interrupt,

    output reg                      interrupt_signal,
    output reg  [1:0]               interrupt_type,
    output reg  [CHANNEL_WIDTH-1:0] interrupt_channel
);

localparam [1:0]
    INT_NULL            = 2'd0,
    RX_THRESHOLD        = 2'd1,
    RX_FIFO_OVERTIME    = 2'd2,
    TX_THRESHOLD        = 2'd3;

localparam IC_FIFO_ROW_WIDTH    = NUM_CHANNELS * IC_FIFO_WIDTH; 
localparam IC_FIFO_DEPTH_WIDTH  = 4;       

function [1:0] encode_type;
    input rx_thr, rx_fov, tx_thr;
    begin
        if      (rx_thr) encode_type = RX_THRESHOLD;
        else if (rx_fov) encode_type = RX_FIFO_OVERTIME;
        else if (tx_thr) encode_type = TX_THRESHOLD;
        else             encode_type = INT_NULL;
    end
endfunction

reg                    snap_valid; 
reg [NUM_CHANNELS-1:0] snap_rx_threshold;
reg [NUM_CHANNELS-1:0] snap_rx_fifo_overtime;
reg [NUM_CHANNELS-1:0] snap_tx_threshold;

reg                     row_empty; 
reg                     next_valid;
reg [1:0]               next_type;
reg [CHANNEL_WIDTH-1:0] next_channel_idx;
reg [CHANNEL_WIDTH-1:0] read_channel_idx;

reg [IC_FIFO_DEPTH_WIDTH-1:0]   fifo_write_ptr;
reg [IC_FIFO_DEPTH_WIDTH-1:0]   fifo_read_ptr;
reg [IC_FIFO_DEPTH_WIDTH:0]     fifo_count;   
reg [IC_FIFO_ROW_WIDTH-1:0]     fifo [0:IC_FIFO_DEPTH-1];

wire fifo_full  = (fifo_count == IC_FIFO_DEPTH);
wire fifo_empty = (fifo_count == 0);

wire do_push    = snap_valid && !fifo_full;
wire do_pop     = !fifo_empty && (row_empty || (cpu_ack && next_valid && (next_channel_idx == NUM_CHANNELS - 1)));
wire [IC_FIFO_ROW_WIDTH-1:0] current_row = fifo[fifo_read_ptr];
wire [IC_FIFO_ROW_WIDTH-1:0] push_row;
wire [NUM_CHANNELS-1:0] any_interrupt = (rx_threshold_interrupt      
                                        |rx_fifo_overtime_interrupt   
                                        |tx_threshold_interrupt);

integer k;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        snap_rx_threshold      <= 0;
        snap_rx_fifo_overtime  <= 0;
        snap_tx_threshold      <= 0;
        snap_valid             <= 1'b0;
    end
    else begin
        snap_valid <= 1'b0;
        if (|any_interrupt) begin
            snap_rx_threshold      <= rx_threshold_interrupt;
            snap_rx_fifo_overtime  <= rx_fifo_overtime_interrupt;
            snap_tx_threshold      <= tx_threshold_interrupt;
            snap_valid             <= 1'b1;
        end
    end
end

genvar g;
generate
    for (g = 0; g < NUM_CHANNELS; g = g + 1) begin : gen_push_row
        wire [1:0] ch_type = encode_type(
            snap_rx_threshold[g],
            snap_rx_fifo_overtime[g],
            snap_tx_threshold[g]
        );
        wire ch_valid = (ch_type != INT_NULL);
        assign push_row[g*IC_FIFO_WIDTH +: IC_FIFO_WIDTH] = {ch_valid, ch_type};
    end
endgenerate

always @(posedge clk) begin
    if (do_push) begin
        fifo[fifo_write_ptr] <= push_row;
    end
end

always @(*) begin
    next_valid       = 1'b0;
    next_channel_idx = read_channel_idx;
    next_type        = INT_NULL;
    row_empty        = 1'b0;

    if (!fifo_empty) begin
        for (k = 0; k < NUM_CHANNELS; k = k + 1) begin
            if (!next_valid && (k[CHANNEL_WIDTH-1:0] >= read_channel_idx)) begin
                if (current_row[k*IC_FIFO_WIDTH + 2]) begin  
                    next_valid       = 1'b1;
                    next_channel_idx = k[CHANNEL_WIDTH-1:0];
                    next_type        = current_row[k*IC_FIFO_WIDTH +: 2];
                end
            end
        end
        if (!next_valid) row_empty = 1'b1;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        read_channel_idx    <= 0;
        interrupt_signal    <= 0;
        interrupt_type      <= INT_NULL;
        interrupt_channel   <= 0;
    end
    else begin
        interrupt_signal  <= 0;
        interrupt_type    <= INT_NULL;
        interrupt_channel <= 0;

        if (!fifo_empty) begin
            if (row_empty) read_channel_idx <= 0;
            else if (cpu_ack && next_valid) begin
                interrupt_signal  <= 1'b1;
                interrupt_type    <= next_type;
                interrupt_channel <= next_channel_idx;

                if (next_channel_idx == NUM_CHANNELS - 1) begin
                    read_channel_idx <= 0;
                end
                else read_channel_idx <= next_channel_idx + 1'b1;
            end
        end
        else read_channel_idx <= 0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        fifo_write_ptr  <= 0;
        fifo_read_ptr   <= 0;
        fifo_count <= 0;
    end
    else begin
        case ({do_push, do_pop})
            2'b10: begin
                fifo_write_ptr  <= fifo_write_ptr + 1'b1;
                fifo_count      <= fifo_count + 1'b1;
            end
            2'b01: begin
                fifo_read_ptr   <= fifo_read_ptr + 1'b1;
                fifo_count      <= fifo_count - 1'b1;
            end
            2'b11: begin
                fifo_write_ptr  <= fifo_write_ptr + 1'b1;
                fifo_read_ptr   <= fifo_read_ptr + 1'b1;
            end
            default: ;
        endcase
    end
end

endmodule
