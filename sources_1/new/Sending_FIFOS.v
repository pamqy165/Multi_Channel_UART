`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:53:27 PM
// Design Name: 
// Module Name: Sending_FIFOS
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

module Sending_FIFOS #(
    parameter FIFO_DEPTH        = 64,
    parameter FIFO_DEPTH_WIDTH  = 6,
    parameter FIFO_THRESHOLD    = 16    
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire [31:0] cpu_data_in,     
    input  wire [2:0]  cpu_data_length,  
    input  wire        cpu_write,  
    input  wire        sr_read, 

    output reg  [7:0]  fifo_data,    
    output reg         fifo_valid,       
    output reg         threshold_interrupt,  
    output wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count 
);

// ===========================================================================
// FIFO RAM  
// ===========================================================================
reg [31:0] memory_data   [0:FIFO_DEPTH-1];
reg [2:0]  memory_length [0:FIFO_DEPTH-1]; 
reg [FIFO_DEPTH_WIDTH-1:0] write_pointer;
reg [FIFO_DEPTH_WIDTH-1:0] read_pointer;
reg [FIFO_DEPTH_WIDTH:0]   fifo_word_count;
reg [FIFO_DEPTH_WIDTH+2:0] fifo_byte_count;

wire fifo_ram_full  = (fifo_word_count == FIFO_DEPTH);
wire fifo_ram_empty = (fifo_word_count == 0);
wire do_cpu_write = cpu_write && !fifo_ram_full;
wire do_fifo_pop; 

always @(posedge clk) begin
    if (do_cpu_write) begin
        memory_data[write_pointer]   <= cpu_data_in;
        memory_length[write_pointer] <= cpu_data_length;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        write_pointer   <= 0;
        read_pointer    <= 0;
        fifo_word_count <= 0;
        fifo_byte_count <= 0;
    end
    else begin
        case ({do_cpu_write, do_fifo_pop})
            2'b10: begin  
                write_pointer   <= write_pointer   + 1'd1;
                fifo_word_count <= fifo_word_count + 1'd1;
                fifo_byte_count <= fifo_byte_count + cpu_data_length;
            end
            2'b01: begin  
                read_pointer    <= read_pointer    + 1'd1;
                fifo_word_count <= fifo_word_count - 1'd1;
                fifo_byte_count <= fifo_byte_count - memory_length[read_pointer];
            end
            2'b11: begin  
                write_pointer   <= write_pointer   + 1'd1;
                read_pointer    <= read_pointer    + 1'd1;
                fifo_byte_count <= fifo_byte_count 
                                   + cpu_data_length 
                                   - memory_length[read_pointer];
            end
            default: ;
        endcase
    end
end

// ===========================================================================
// 32-BIT REGISTER 
// ===========================================================================
localparam [1:0]
    IDLE = 2'd0,
    LOAD = 2'd1,
    SEND = 2'd2;

reg [1:0]   state;
reg [31:0]  reg32;      
reg [2:0]   reg32_byte_count;  
reg [1:0]   byte_index;
reg [FIFO_DEPTH_WIDTH-1:0] pop_addr;       


wire [2:0] remaining_bytes = (state == SEND)? (reg32_byte_count - {1'b0, byte_index}) : 3'd0;

assign do_fifo_pop = (state == IDLE) && !fifo_ram_empty;
assign fifo_total_count = fifo_byte_count + remaining_bytes;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state               <= IDLE;
        pop_addr            <= 0;
        reg32               <= 32'd0;
        reg32_byte_count    <= 3'd0;
        byte_index          <= 2'd0;
        fifo_data           <= 8'd0;
        fifo_valid          <= 1'b0;
    end
    else begin
        case (state)
            IDLE: begin
                fifo_valid <= 1'b0;
                if (!fifo_ram_empty) begin
                    pop_addr    <= read_pointer; 
                    state       <= LOAD;
                end
            end

            LOAD: begin
                reg32               <= memory_data[pop_addr];
                reg32_byte_count    <= memory_length[pop_addr];
                byte_index          <= 2'd0;
                state               <= SEND;
            end

            SEND: begin
                if (!fifo_valid) begin
                    case (byte_index)
                        2'd0: fifo_data <= reg32[7:0];
                        2'd1: fifo_data <= reg32[15:8];
                        2'd2: fifo_data <= reg32[23:16];
                        2'd3: fifo_data <= reg32[31:24];
                    endcase
                    fifo_valid <= 1'b1;
                end
                else if (sr_read) begin
                    fifo_valid <= 1'b0;
                    if (byte_index == (reg32_byte_count - 1'b1)) begin
                        state <= IDLE;
                    end
                    else begin
                        byte_index <= byte_index + 1'b1;
                    end
                end
            end

            default: state <= IDLE;
        endcase
    end
end

// ===========================================================================
// THRESHOLD INTERRUPT
// ===========================================================================
wire above_threshold = (fifo_word_count >= FIFO_THRESHOLD);
reg  prev_above_threshold;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        threshold_interrupt  <= 1'b0;
        prev_above_threshold <= 1'b0;
    end
    else begin
        threshold_interrupt  <= 1'b0;
        prev_above_threshold <= above_threshold;
        if (!above_threshold && prev_above_threshold) threshold_interrupt  <= 1'b1;
    end
end

endmodule
