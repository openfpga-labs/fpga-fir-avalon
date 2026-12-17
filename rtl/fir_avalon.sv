// FIR filter with Avalon-ST sample streams (readyLatency = 0).
//
// Coefficients are still plain ports; the register interface comes next.
`timescale 1ns/1ps
module fir_avalon #(
    parameter int N_TAPS    = 32,
    parameter int DATA_W    = 16,
    parameter int COEF_W    = 16,
    parameter int OUT_SHIFT = 15
) (
    input  logic                     clk,
    input  logic                     reset_n,
    input  logic signed [COEF_W-1:0] coef [N_TAPS],

    // Sink: input samples
    input  logic                     asi_valid,
    output logic                     asi_ready,
    input  logic [DATA_W-1:0]        asi_data,

    // Source: filtered samples
    output logic                     aso_valid,
    input  logic                     aso_ready,
    output logic [DATA_W-1:0]        aso_data
);
    logic                     rst_n;
    logic                     core_en;
    logic                     core_valid;
    logic signed [DATA_W-1:0] core_data;

    reset_sync u_reset (.clk(clk), .arst_n(reset_n), .rst_n(rst_n));

    // The whole core freezes when the output buffer is full.
    assign asi_ready = core_en && rst_n;

    fir_core #(
        .N_TAPS(N_TAPS), .DATA_W(DATA_W), .COEF_W(COEF_W), .OUT_SHIFT(OUT_SHIFT)
    ) u_core (
        .clk(clk), .rst_n(rst_n), .en(core_en), .coef(coef),
        .in_valid(asi_valid && asi_ready), .in_data(asi_data),
        .out_valid(core_valid), .out_data(core_data), .out_sat()
    );

    skid_buffer #(.W(DATA_W)) u_skid (
        .clk(clk), .rst_n(rst_n),
        .in_valid(core_valid), .in_ready(core_en), .in_data(core_data),
        .out_valid(aso_valid), .out_ready(aso_ready), .out_data(aso_data)
    );
endmodule
