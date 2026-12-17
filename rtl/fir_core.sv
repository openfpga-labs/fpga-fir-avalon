// Transposed-form FIR filter.
//
// Pipeline, one register per step:
//   1. x_r      input sample
//   2. prod[k]  x_r * coef[k]
//   3. z[k]     prod[k] + z[k+1]
//   4. out_data round, shift and saturate z[0]
//
// Each step has a valid bit, so gaps in the input do not disturb the filter
// state. When en is low the whole pipeline holds.
`timescale 1ns/1ps
module fir_core #(
    parameter int N_TAPS    = 32,
    parameter int DATA_W    = 16,
    parameter int COEF_W    = 16,
    parameter int OUT_SHIFT = 15
) (
    input  logic                     clk,
    input  logic                     rst_n,      // async assert, sync de-assert
    input  logic                     en,         // pipeline enable
    input  logic signed [COEF_W-1:0] coef [N_TAPS],
    input  logic                     in_valid,
    input  logic signed [DATA_W-1:0] in_data,
    output logic                     out_valid,
    output logic signed [DATA_W-1:0] out_data,
    output logic                     out_sat     // out_data was clamped
);
    localparam int PROD_W = DATA_W + COEF_W;
    localparam int ACC_W  = PROD_W + $clog2(N_TAPS);

    // Half an output LSB, for round-half-up (zero when OUT_SHIFT is 0).
    localparam logic signed [ACC_W-1:0] HALF    = (ACC_W'(1) << OUT_SHIFT) >> 1;
    localparam logic signed [ACC_W-1:0] OUT_MAX = (ACC_W'(1) << (DATA_W - 1)) - 1;
    localparam logic signed [ACC_W-1:0] OUT_MIN = -(ACC_W'(1) << (DATA_W - 1));

    logic signed [DATA_W-1:0] x_r;
    logic signed [PROD_W-1:0] prod [N_TAPS];
    logic signed [ACC_W-1:0]  z    [N_TAPS];
    logic                     v1, v2, v3;

    // No reset on the multiplier registers: their contents are only used when
    // the matching valid bit is set, and leaving reset off gives the fitter
    // more freedom to pack them into the DSP blocks.
    always_ff @(posedge clk) begin
        if (en && in_valid)
            x_r <= in_data;
        if (en && v1)
            for (int k = 0; k < N_TAPS; k++)
                prod[k] <= x_r * coef[k];
    end

    // Adder chain. It must start from zero, so it is reset.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int k = 0; k < N_TAPS; k++)
                z[k] <= '0;
        end else if (en && v2) begin
            for (int k = 0; k < N_TAPS - 1; k++)
                z[k] <= z[k+1] + ACC_W'(prod[k]);
            z[N_TAPS-1] <= ACC_W'(prod[N_TAPS-1]);
        end
    end

    logic signed [ACC_W-1:0] shifted;
    assign shifted = (z[0] + HALF) >>> OUT_SHIFT;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v1        <= 1'b0;
            v2        <= 1'b0;
            v3        <= 1'b0;
            out_valid <= 1'b0;
            out_data  <= '0;
            out_sat   <= 1'b0;
        end else if (en) begin
            v1        <= in_valid;
            v2        <= v1;
            v3        <= v2;
            out_valid <= v3;
            if (v3) begin
                if (shifted > OUT_MAX) begin
                    out_data <= OUT_MAX[DATA_W-1:0];
                    out_sat  <= 1'b1;
                end else if (shifted < OUT_MIN) begin
                    out_data <= OUT_MIN[DATA_W-1:0];
                    out_sat  <= 1'b1;
                end else begin
                    out_data <= shifted[DATA_W-1:0];
                    out_sat  <= 1'b0;
                end
            end
        end
    end
endmodule
