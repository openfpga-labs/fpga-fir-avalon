// FIR filter with Avalon-ST sample streams (readyLatency = 0) and an
// Avalon-MM slave for control, status and coefficients.
`timescale 1ns/1ps
module fir_avalon #(
    parameter int N_TAPS    = 32,
    parameter int DATA_W    = 16,
    parameter int COEF_W    = 16,
    parameter int OUT_SHIFT = 15,
    parameter int ADDR_W    = 8
) (
    input  logic              clk,
    input  logic              reset_n,

    // Control and status (word addresses)
    input  logic [ADDR_W-1:0] avs_address,
    input  logic              avs_read,
    output logic [31:0]       avs_readdata,
    input  logic              avs_write,
    input  logic [31:0]       avs_writedata,

    // Sink: input samples
    input  logic              asi_valid,
    output logic              asi_ready,
    input  logic [DATA_W-1:0] asi_data,

    // Source: filtered samples
    output logic              aso_valid,
    input  logic              aso_ready,
    output logic [DATA_W-1:0] aso_data
);
    logic                     rst_n;
    logic                     enable;
    logic                     core_en;
    logic                     core_valid;
    logic                     core_sat;
    logic                     mult_busy;
    logic signed [DATA_W-1:0] core_data;
    logic signed [COEF_W-1:0] coef [N_TAPS];

    reset_sync u_reset (.clk(clk), .arst_n(reset_n), .rst_n(rst_n));

    // The whole core freezes when the output buffer is full.
    assign asi_ready = core_en && rst_n && enable;

    avmm_regs #(.N_TAPS(N_TAPS), .COEF_W(COEF_W), .ADDR_W(ADDR_W)) u_regs (
        .clk(clk), .rst_n(rst_n),
        .avs_address(avs_address), .avs_read(avs_read), .avs_readdata(avs_readdata),
        .avs_write(avs_write), .avs_writedata(avs_writedata),
        .sample_in(asi_valid && asi_ready),
        .sample_out(aso_valid && aso_ready),
        .saturated(core_valid && core_en && core_sat),
        // New coefficients must not overtake a sample waiting to be multiplied.
        .apply_ok(!mult_busy || core_en),
        .enable(enable), .coef(coef)
    );

    fir_core #(
        .N_TAPS(N_TAPS), .DATA_W(DATA_W), .COEF_W(COEF_W), .OUT_SHIFT(OUT_SHIFT)
    ) u_core (
        .clk(clk), .rst_n(rst_n), .en(core_en), .coef(coef),
        .in_valid(asi_valid && asi_ready), .in_data(asi_data),
        .mult_busy(mult_busy),
        .out_valid(core_valid), .out_data(core_data), .out_sat(core_sat)
    );

    skid_buffer #(.W(DATA_W)) u_skid (
        .clk(clk), .rst_n(rst_n),
        .in_valid(core_valid), .in_ready(core_en), .in_data(core_data),
        .out_valid(aso_valid), .out_ready(aso_ready), .out_data(aso_data)
    );
endmodule
