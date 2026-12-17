// Trivial registered adder used only to confirm the simulator flow works.
`timescale 1ns/1ps
module smoke_dut (
    input  logic       clk,
    input  logic [7:0] a,
    input  logic [7:0] b,
    output logic [8:0] sum
);
    always_ff @(posedge clk)
        sum <= a + b;
endmodule
