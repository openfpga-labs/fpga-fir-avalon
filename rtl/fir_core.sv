// Direct-form FIR filter with a pipelined adder tree.
//
// Pipeline, one register per step:
//   1. x[k]      sample delay line
//   2. prod[k]   x[k] * coef[k]
//   3. tree      clog2(N_TAPS) levels of two-input adders
//   4. out_data  round, shift and saturate the tree result
//
// All products of one output are formed on the same clock edge, so each output
// uses exactly one set of coefficients. Latency is clog2(N_TAPS) + 3 cycles.
// Each step has a valid bit, and the whole pipeline holds when en is low.
`timescale 1ns/1ps
module fir_core #(
    parameter int N_TAPS    = 32,   // 2 or more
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
    output logic                     mult_busy,  // a sample is waiting for the multipliers
    output logic                     out_valid,
    output logic signed [DATA_W-1:0] out_data,
    output logic                     out_sat     // out_data was clamped
);
    localparam int LEVELS = $clog2(N_TAPS);
    localparam int LEAVES = 1 << LEVELS;
    localparam int PROD_W = DATA_W + COEF_W;
    localparam int ACC_W  = PROD_W + LEVELS;

    // Half an output LSB, for round-half-up (zero when OUT_SHIFT is 0).
    localparam logic signed [ACC_W-1:0] HALF    = (ACC_W'(1) << OUT_SHIFT) >> 1;
    localparam logic signed [ACC_W-1:0] OUT_MAX = (ACC_W'(1) << (DATA_W - 1)) - 1;
    localparam logic signed [ACC_W-1:0] OUT_MIN = -(ACC_W'(1) << (DATA_W - 1));

    logic signed [DATA_W-1:0] x    [N_TAPS];              // x[0] is newest
    logic signed [PROD_W-1:0] prod [N_TAPS];
    logic signed [ACC_W-1:0]  tree [LEVELS+1][LEAVES];    // level 0 = products
    logic        [LEVELS+1:0] vld;                        // valid bit per step

    assign mult_busy = vld[0];

    // The delay line is filter state, so it is reset.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int k = 0; k < N_TAPS; k++)
                x[k] <= '0;
        end else if (en && in_valid) begin
            x[0] <= in_data;
            for (int k = 1; k < N_TAPS; k++)
                x[k] <= x[k-1];
        end
    end

    // No reset on the datapath below: values are used only when marked valid.
    always_ff @(posedge clk) begin
        if (en && vld[0])
            for (int k = 0; k < N_TAPS; k++)
                prod[k] <= x[k] * coef[k];
    end

    // Quartus needs the generate keyword and separately declared genvars.
    genvar i, j, l;

    generate
        for (i = 0; i < LEAVES; i = i + 1) begin : g_leaf
            if (i < N_TAPS) begin : g_prod
                assign tree[0][i] = ACC_W'(prod[i]);
            end else begin : g_zero
                assign tree[0][i] = '0;
            end
        end

        for (l = 1; l <= LEVELS; l = l + 1) begin : g_level
            for (j = 0; j < (LEAVES >> l); j = j + 1) begin : g_add
                always_ff @(posedge clk)
                    if (en && vld[l])
                        tree[l][j] <= tree[l-1][2*j] + tree[l-1][2*j+1];
            end
        end
    endgenerate

    logic signed [ACC_W-1:0] shifted;
    assign shifted = (tree[LEVELS][0] + HALF) >>> OUT_SHIFT;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            vld       <= '0;
            out_valid <= 1'b0;
            out_data  <= '0;
            out_sat   <= 1'b0;
        end else if (en) begin
            vld       <= {vld[LEVELS:0], in_valid};
            out_valid <= vld[LEVELS+1];
            if (vld[LEVELS+1]) begin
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
