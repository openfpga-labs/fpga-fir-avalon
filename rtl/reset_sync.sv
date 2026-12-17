// Reset synchroniser: asserts immediately, releases in step with the clock.
`timescale 1ns/1ps
module reset_sync (
    input  logic clk,
    input  logic arst_n,   // asynchronous reset in
    output logic rst_n     // safe to use in the clk domain
);
    logic meta;

    always_ff @(posedge clk or negedge arst_n) begin
        if (!arst_n) begin
            meta  <= 1'b0;
            rst_n <= 1'b0;
        end else begin
            meta  <= 1'b1;
            rst_n <= meta;
        end
    end
endmodule
