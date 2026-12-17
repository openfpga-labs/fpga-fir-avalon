// Two-entry buffer for a valid/ready stream. All outputs are registers, so it
// breaks the combinational path from out_ready back to the producer.
//
// in_ready is a register, so the producer learns of a stall one cycle late.
// The "skid" register catches the one word sent in that cycle.
`timescale 1ns/1ps
module skid_buffer #(
    parameter int W = 16
) (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         in_valid,
    output logic         in_ready,
    input  logic [W-1:0] in_data,
    output logic         out_valid,
    input  logic         out_ready,
    output logic [W-1:0] out_data
);
    logic         skid_valid;
    logic [W-1:0] skid_data;

    assign in_ready = !skid_valid;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid  <= 1'b0;
            out_data   <= '0;
            skid_valid <= 1'b0;
            skid_data  <= '0;
        end else if (!out_valid || out_ready) begin
            // Output is free: refill it, oldest word first.
            out_valid  <= skid_valid || in_valid;
            out_data   <= skid_valid ? skid_data : in_data;
            skid_valid <= 1'b0;
        end else if (in_valid && in_ready) begin
            // Output is blocked: park the incoming word.
            skid_valid <= 1'b1;
            skid_data  <= in_data;
        end
    end
endmodule
