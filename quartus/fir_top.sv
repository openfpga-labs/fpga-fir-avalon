// Top level for the Quartus build: wraps the Platform Designer system.
// In a real design the three interfaces would connect to other blocks.
`timescale 1ns/1ps
module fir_top (
    input  logic        clk,
    input  logic        reset_n,

    // Control and status (Avalon-MM slave)
    input  logic [7:0]  csr_address,
    input  logic        csr_read,
    output logic [31:0] csr_readdata,
    input  logic        csr_write,
    input  logic [31:0] csr_writedata,

    // Input samples (Avalon-ST sink)
    input  logic        sink_valid,
    output logic        sink_ready,
    input  logic [15:0] sink_data,

    // Filtered samples (Avalon-ST source)
    output logic        source_valid,
    input  logic        source_ready,
    output logic [15:0] source_data
);
    fir_system u_system (
        .clk_clk       (clk),
        .reset_reset_n (reset_n),
        .csr_address   (csr_address),
        .csr_read      (csr_read),
        .csr_readdata  (csr_readdata),
        .csr_write     (csr_write),
        .csr_writedata (csr_writedata),
        .sink_valid    (sink_valid),
        .sink_ready    (sink_ready),
        .sink_data     (sink_data),
        .source_valid  (source_valid),
        .source_ready  (source_ready),
        .source_data   (source_data)
    );
endmodule
