`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:53:04 PM
// Design Name: 
// Module Name: Receiving_FIFOS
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

module Receiving_FIFOS #(
    parameter FIFO_DEPTH                = 64,
    parameter FIFO_DEPTH_WIDTH          = 6,
    parameter FIFO_THRESHOLD            = 16,
    parameter REG32_OVERTIME_TIMEOUT    = 16 * 12 + 20,      // Doi max 12 bit
    parameter REG32_OVERTIME_WIDTH      = 8,
    parameter FIFO_OVERTIME_TIMEOUT     = 16 * 12 * 4 + 20,   // Doi max 1 word
    parameter FIFO_OVERTIME_WIDTH       = 10        
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        baud16_en,
    input  wire [7:0]  fifo_data,       
    input  wire        fifo_en,         
    input  wire        cpu_read,  

    output reg  [31:0] cpu_data_out,  
    output reg  [2:0]  cpu_data_length_out,  
    output reg         threshold_interrupt, 
    output reg         reg32_overtime_interrupt, 
    output reg         fifo_overtime_interrupt,    
    output wire [FIFO_DEPTH_WIDTH+2:0] fifo_total_count  
);

reg [31:0] reg32;       
reg [2:0]  reg32_byte_count;  

reg [31:0] memory_data [0:FIFO_DEPTH-1];   
reg [2:0]  memory_length  [0:FIFO_DEPTH-1];   
reg [FIFO_DEPTH_WIDTH-1:0] write_ptr;   
reg [FIFO_DEPTH_WIDTH-1:0] read_ptr;   
reg [FIFO_DEPTH_WIDTH:0]   fifo_word_count; 
reg [FIFO_DEPTH_WIDTH+2:0] fifo_byte_count;

wire reg32_full     = (reg32_byte_count == 3'd4);
wire reg32_nonempty = (reg32_byte_count >  3'd0);
wire reg32_overtime_flush;
wire reg32_flush;  

wire fifo_ram_full  = (fifo_word_count == FIFO_DEPTH);
wire fifo_ram_empty = (fifo_word_count == 0);
wire do_cpu_read = cpu_read && !fifo_ram_empty;

assign reg32_flush = (reg32_full || reg32_overtime_flush) && !fifo_ram_full && reg32_nonempty;
assign fifo_total_count = fifo_byte_count + reg32_byte_count;

// ===========================================================================
// REGISTER_32_BIT_BUFFER
// ===========================================================================
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        reg32 <= 32'd0;
        reg32_byte_count <= 3'd0;
    end
    else begin
        if (reg32_flush) begin
            if (fifo_en) begin
                reg32 <= {24'd0, fifo_data};
                reg32_byte_count <= 3'd1;
            end
            else begin
                reg32  <= 32'd0;
                reg32_byte_count <= 3'd0;  
            end
        end
        else if (fifo_en && !reg32_full && !fifo_ram_full) begin
            case (reg32_byte_count)
                3'd0: reg32[7:0]   <= fifo_data;
                3'd1: reg32[15:8]  <= fifo_data;
                3'd2: reg32[23:16] <= fifo_data;
                3'd3: reg32[31:24] <= fifo_data;
                default: ;
            endcase
            reg32_byte_count <= reg32_byte_count + 1'd1;
        end
    end
end

// ===========================================================================
// FIFO_RAM
// ===========================================================================
always @(posedge clk) begin
    if (reg32_flush) begin
        memory_data[write_ptr]      <= reg32;
        memory_length[write_ptr]    <= reg32_full ? 3'd4 : reg32_byte_count;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        write_ptr       <= 0;
        read_ptr        <= 0;
        fifo_word_count <= 0;
        fifo_byte_count <= 0;
    end
    else begin
        case ({reg32_flush, do_cpu_read})
            2'b10: begin
                write_ptr       <= write_ptr    + 1'd1;
                fifo_word_count <= fifo_word_count  + 1'd1;
                fifo_byte_count <= fifo_byte_count + (reg32_full ? 3'd4 : reg32_byte_count);
            end
            2'b01: begin 
                read_ptr        <= read_ptr  + 1'd1;
                fifo_word_count <= fifo_word_count  - 1'd1;
                fifo_byte_count <= fifo_byte_count - memory_length[read_ptr];
            end
            2'b11: begin
                write_ptr       <= write_ptr    + 1'd1;
                read_ptr        <= read_ptr  + 1'd1;
                fifo_byte_count <= fifo_byte_count 
                                   + (reg32_full ? 3'd4 : reg32_byte_count)
                                   - memory_length[read_ptr];
            end
            default: ;
        endcase
    end
end

// ===========================================================================
// READING CONTROL
// ===========================================================================
always @(posedge clk) begin
    if (!rst_n) begin
        cpu_data_out        <= 32'd0;
        cpu_data_length_out <= 3'd0;
    end
    else if (do_cpu_read) begin
        cpu_data_out        <= memory_data[read_ptr];
        cpu_data_length_out <= memory_length[read_ptr];
    end
end

// ===========================================================================
// OVERTIME CONTROLLER REGISTER_32_BIT_BUFFER
// ===========================================================================
reg [REG32_OVERTIME_WIDTH-1:0] reg32_overtime_counter;
reg reg32_overtime_flush_flag;

wire reg32_overtime_active = reg32_nonempty && !reg32_full;

assign reg32_overtime_flush = reg32_overtime_flush_flag;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        reg32_overtime_counter    <= 0;
        reg32_overtime_flush_flag <= 1'b0;
        reg32_overtime_interrupt  <= 1'b0;
    end
    else begin
        reg32_overtime_interrupt  <= 1'b0;
        reg32_overtime_flush_flag <= 1'b0;
        if (!reg32_overtime_active  || fifo_en || reg32_flush) reg32_overtime_counter <= 0;
        else if (baud16_en) begin
            if (reg32_overtime_counter == REG32_OVERTIME_TIMEOUT - 1) begin
                reg32_overtime_counter    <= 0;
                reg32_overtime_flush_flag <= 1'b1;
                reg32_overtime_interrupt  <= 1'b1;
            end
            else reg32_overtime_counter <= reg32_overtime_counter + 1'd1;
        end
    end     
end

// ===========================================================================
// OVERTIME CONTROLLER FIFO_RAM
// ===========================================================================
reg [FIFO_OVERTIME_WIDTH-1:0] fifo_overtime_counter;
reg prev_above_fifo_threshold;

wire above_fifo_threshold = (fifo_word_count >= FIFO_THRESHOLD);
wire fifo_overtime_active = !fifo_ram_empty && !above_fifo_threshold;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        fifo_overtime_counter   <= 0;
        fifo_overtime_interrupt <= 1'b0;
    end
    else begin
        fifo_overtime_interrupt <= 1'b0;
        if (!fifo_overtime_active || do_cpu_read || reg32_flush) fifo_overtime_counter <= 0;
        else if (baud16_en) begin
            if (fifo_overtime_counter == FIFO_OVERTIME_TIMEOUT - 1) begin
                fifo_overtime_counter   <= 0;
                fifo_overtime_interrupt <= 1'b1;
            end
            else
                fifo_overtime_counter <= fifo_overtime_counter + 1'd1;
        end
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        threshold_interrupt       <= 1'b0;
        prev_above_fifo_threshold <= 1'b0;
    end
    else begin
        threshold_interrupt       <= 1'b0;
        prev_above_fifo_threshold <= above_fifo_threshold;
        if (above_fifo_threshold && !prev_above_fifo_threshold) threshold_interrupt <= 1'b1;
    end
end
 
endmodule
