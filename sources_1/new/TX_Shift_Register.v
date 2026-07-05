`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:53:04 PM
// Design Name: 
// Module Name: TX_Shift_Register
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

module TX_Shift_Register #(
    parameter DATA_BITS = 8
)(
    input  wire       clk,
    input  wire       baud16_en,
    input  wire       rst_n,
    input  wire [7:0] fifo_data,
    input  wire       fifo_valid,
    input  wire       parity_en,
    input  wire       parity_type,   
    input  wire [1:0] stop_bits,     

    output reg        sr_read,
    output reg        txd,
    output reg        tx_busy
);

localparam [2:0]
    IDLE   = 3'd0,
    START  = 3'd1,
    SEND   = 3'd2,
    PARITY = 3'd3,
    STOP   = 3'd4;

reg [2:0]  state;
reg [7:0]  shift_reg;
reg [3:0]  bit_cnt;
reg [1:0]  stop_cnt;
reg [3:0]  sample_cnt;
reg        xor_result;

wire parity_bit = parity_type ? ~xor_result : xor_result;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state           <= IDLE;
        shift_reg       <= 8'd0;
        bit_cnt         <= 4'd0;
        stop_cnt        <= 2'd0;
        sample_cnt      <= 4'd0;
        xor_result      <= 1'b0;
        txd             <= 1'b1;
        tx_busy         <= 1'b0;
        sr_read         <= 1'b0;
    end
    else begin
        sr_read <= 1'b0;
        if (baud16_en) begin
            case (state)
                IDLE: begin
                    shift_reg       <= 8'd0;
                    bit_cnt         <= 4'd0;
                    stop_cnt        <= 2'd0;
                    sample_cnt      <= 4'd0;
                    txd             <= 1'b1;
                    tx_busy         <= 1'b0;
                    if (fifo_valid) begin
                        shift_reg  <= fifo_data;
                        xor_result <= ^fifo_data[DATA_BITS-1:0];
                        sr_read    <= 1'b1;
                        tx_busy    <= 1'b1;
                        txd        <= 1'b0;
                        sample_cnt <= 4'd0;
                        state      <= START;
                    end
                end

                START: begin
                    if (sample_cnt == 4'd15) begin
                        txd         <= shift_reg[0];
                        sample_cnt  <= 4'd0;
                        state       <= SEND;
                    end
                    else sample_cnt <= sample_cnt + 1'b1;
                end

                SEND: begin
                    if (sample_cnt == 4'd15) begin
                        txd         <= shift_reg[0];
                        sample_cnt  <= 4'd0;
                        bit_cnt     <= bit_cnt + 1'b1;
                        if (bit_cnt == (DATA_BITS - 1)) begin
                            if (parity_en) begin
                                txd     <= parity_bit;
                                state   <= PARITY;
                            end
                            else begin
                                txd         <= 1'b1;
                                stop_cnt    <= 2'd0;
                                state       <= STOP;
                            end
                        end
                    end
                    else begin
                        if (sample_cnt == 4'd0) shift_reg <= {1'b0, shift_reg[7:1]};
                        sample_cnt <= sample_cnt + 1'b1;
                    end
                end
    
                PARITY: begin
                    if (sample_cnt == 4'd15) begin
                        txd        <= 1'b1;
                        sample_cnt <= 4'd0;
                        stop_cnt   <= 2'd0;
                        state      <= STOP;
                    end
                    else sample_cnt <= sample_cnt + 1'b1;
                end

                STOP: begin
                    if (sample_cnt == 4'd15) begin
                        txd         <= 1'b1;
                        sample_cnt  <= 4'd0;
                        stop_cnt    <= stop_cnt + 1'b1;
                        if (stop_cnt == (stop_bits - 1'b1)) begin
                            if (fifo_valid) begin
                                shift_reg  <= fifo_data;
                                xor_result <= ^fifo_data[DATA_BITS-1:0];
                                sr_read    <= 1'b1;
                                tx_busy    <= 1'b1;
                                bit_cnt    <= 4'd0;
                                txd        <= 1'b0;
                                sample_cnt <= 4'd0;
                                state      <= START;
                            end
                            else begin
                                tx_busy <= 1'b0;
                                state   <= IDLE;
                            end
                        end
                    end
                    else sample_cnt <= sample_cnt + 1'b1;
                end

                default: state <= IDLE;
            endcase
        end
    end
end

endmodule
