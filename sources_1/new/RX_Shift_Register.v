`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/24/2026 09:48:56 PM
// Design Name: 
// Module Name: RX_Shift_Register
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

module RX_Shift_Register #(
    parameter DATA_BITS = 8
)(
    input  wire       clk,
    input  wire       baud16_en,
    input  wire       rst_n,
    input  wire       rxd,
    input  wire       parity_en,
    input  wire       parity_type,   
    input  wire [1:0] stop_bits,    

    output reg  [7:0] fifo_data,
    output reg        fifo_write,
    output reg        frame_err,
    output reg        parity_err
);

localparam [2:0]
    IDLE   = 3'd0,
    START  = 3'd1,
    DATA   = 3'd2,
    CHECK  = 3'd3,
    STOP   = 3'd4,
    NOTIFY = 3'd5;

reg [2:0]  state;
reg [3:0]  sample_cnt;
reg [3:0]  bit_cnt;
reg [7:0]  shift_reg;
reg        parity_calc;
reg [1:0]  stop_cnt;
reg        rxd_sync0, rxd_sync1;

wire rxd_s = rxd_sync1;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rxd_sync0 <= 1'b1;
        rxd_sync1 <= 1'b1;
    end
    else begin
        rxd_sync0 <= rxd;
        rxd_sync1 <= rxd_sync0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state       <= IDLE;
        sample_cnt  <= 4'd0;
        bit_cnt     <= 4'd0;
        shift_reg   <= 8'd0;
        parity_calc <= 1'b0;
        stop_cnt    <= 2'd0;
        fifo_data   <= 8'd0;
        fifo_write  <= 1'b0;
        frame_err   <= 1'b0;
        parity_err  <= 1'b0;
    end
    else begin
        fifo_write <= 1'b0;
        frame_err  <= 1'b0;
        parity_err <= 1'b0;
        if (baud16_en) begin
            case (state)
                IDLE: begin
                    shift_reg   <= 8'd0;
                    bit_cnt     <= 4'd0;
                    parity_calc <= 1'b0;
                    stop_cnt    <= 2'd0;
                    if (rxd_s == 1'b0) begin
                        state      <= START;
                        sample_cnt <= 4'd0;
                    end
                end

                START: begin
                    if (sample_cnt == 4'd7) begin
                        sample_cnt <= 4'd0;
                        if (rxd_s == 1'b0) state <= DATA;
                        else begin
                            state     <= IDLE;
                            frame_err <= 1'b1;  
                        end
                    end
                    else sample_cnt <= sample_cnt + 1'b1;
                end

                DATA: begin
                    if (sample_cnt == 4'd15) begin
                        sample_cnt  <= 4'd0;
                        shift_reg   <= {rxd_s, shift_reg[7:1]};
                        parity_calc <= parity_calc ^ rxd_s;
                        bit_cnt     <= bit_cnt + 1'b1;
                        if (bit_cnt == (DATA_BITS - 1)) begin
                            stop_cnt <= 2'd0;
                            state    <= parity_en ? CHECK : STOP;
                        end
                    end
                    else sample_cnt <= sample_cnt + 1'b1;
                end

                CHECK: begin
                    if (sample_cnt == 4'd15) begin
                        sample_cnt <= 4'd0;
                        if ((parity_type == 1'b0 && (parity_calc ^ rxd_s) != 1'b0) ||
                            (parity_type == 1'b1 && (parity_calc ^ rxd_s) != 1'b1)) begin
                            parity_err  <= 1'b1;
                            state       <= IDLE;
                        end
                        else begin
                            parity_err  <= 1'b0;
                            stop_cnt    <= 2'd0;
                            state       <= STOP;
                        end
                    end
                    else sample_cnt <= sample_cnt + 1'b1;
                end

                STOP: begin
                    if (sample_cnt == 4'd15) begin
                        sample_cnt <= 4'd0;
                        if (rxd_s != 1'b1) begin
                            frame_err <= 1'b1;
                            state     <= IDLE;
                        end
                        else begin
                            stop_cnt <= stop_cnt + 1'b1;
                            if (stop_cnt == (stop_bits - 1'b1)) begin
                                fifo_data <= shift_reg >> (8 - DATA_BITS);
                                fifo_write <= 1'b1;
                                state     <= NOTIFY;
                            end
                        end
                    end
                    else sample_cnt <= sample_cnt + 1'b1;
                end

                NOTIFY: begin
                    if (rxd_s == 1'b0) begin
                        shift_reg   <= 8'd0;
                        bit_cnt     <= 4'd0;
                        parity_calc <= 1'b0;
                        stop_cnt    <= 2'd0;
                        sample_cnt  <= 4'd0;
                        state       <= START;
                    end
                    else state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end
end

endmodule
