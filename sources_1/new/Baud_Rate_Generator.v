`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:53:04 PM
// Design Name: 
// Module Name: Baud_Rate_Generator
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

module Baud_Rate_Generator #(
    parameter CLK_FREQ = 50_000_000,
    parameter NUM_CHANNELS  = 16,
    parameter CHANNEL_WIDTH = 4
)(
    input  wire         clk,
    input  wire         rst_n,
    input  wire         cpu_baud_write,          
    input  wire [2:0]   cpu_baud_select, 
    input  wire [CHANNEL_WIDTH-1:0] cpu_baud_channel,

    output wire [NUM_CHANNELS-1:0]  baud16_en
);

localparam [10:0] DIV_2400   = CLK_FREQ / (2400   * 16);  
localparam [10:0] DIV_9600   = CLK_FREQ / (9600   * 16);  
localparam [10:0] DIV_19200  = CLK_FREQ / (19200  * 16); 
localparam [10:0] DIV_38400  = CLK_FREQ / (38400  * 16);  
localparam [10:0] DIV_115200 = CLK_FREQ / (115200 * 16); 

reg [10:0] count_2400, count_9600, count_19200,
           count_38400, count_115200;
reg [2:0] baud_select [0:NUM_CHANNELS-1];
reg baud_en_2400, baud_en_9600, baud_en_19200, 
    baud_en_38400, baud_en_115200;

integer k;
genvar  i;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        count_2400   <= 0; baud_en_2400   <= 1'b0;
        count_9600   <= 0; baud_en_9600   <= 1'b0;
        count_19200  <= 0; baud_en_19200  <= 1'b0;
        count_38400  <= 0; baud_en_38400  <= 1'b0;
        count_115200 <= 0; baud_en_115200 <= 1'b0;
    end
    else begin
        baud_en_2400 <= 1'b0;
        if (count_2400 == DIV_2400 - 1) begin
            count_2400  <= 0;
            baud_en_2400 <= 1'b1;
        end 
        else count_2400  <= count_2400 + 1'b1;
 
        baud_en_9600 <= 1'b0;
        if (count_9600 == DIV_9600 - 1) begin
            count_9600  <= 0;
            baud_en_9600 <= 1'b1;
        end 
        else count_9600  <= count_9600 + 1'b1;
 
        baud_en_19200 <= 1'b0;
        if (count_19200 == DIV_19200 - 1) begin
            count_19200  <= 0;
            baud_en_19200 <= 1'b1;
        end 
        else count_19200  <= count_19200 + 1'b1;
 
        baud_en_38400 <= 1'b0;
        if (count_38400 == DIV_38400 - 1) begin
            count_38400  <= 0;
            baud_en_38400 <= 1'b1;
        end 
        else count_38400  <= count_38400 + 1'b1;
 
        baud_en_115200 <= 1'b0;
        if (count_115200 == DIV_115200 - 1) begin
            count_115200  <= 0;
            baud_en_115200 <= 1'b1;
        end 
        else count_115200  <= count_115200 + 1'b1;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) for (k = 0; k < NUM_CHANNELS; k = k + 1) 
        baud_select[k] <= 3'd1; 
    else if (cpu_baud_write && (cpu_baud_channel < NUM_CHANNELS)) 
        baud_select[cpu_baud_channel] <= cpu_baud_select;
end

generate
    for (i = 0; i < NUM_CHANNELS; i = i + 1) 
        begin : generator_baud_rate
            wire baud = (baud_select[i] == 3'd0) ? baud_en_2400   :
                           (baud_select[i] == 3'd1) ? baud_en_9600   :
                           (baud_select[i] == 3'd2) ? baud_en_19200  :
                           (baud_select[i] == 3'd3) ? baud_en_38400  :
                           (baud_select[i] == 3'd4) ? baud_en_115200 : 
                            baud_en_9600;
            assign baud16_en[i] = baud;
        end
endgenerate

endmodule
