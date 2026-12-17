// Avalon-MM control and status registers, with double-buffered coefficients.
//
// Word address = byte address / 4. Read latency is 1 cycle, no waitrequest.
//   0x00 CTRL      0x01 STATUS     0x02 IN_COUNT
//   0x03 OUT_COUNT 0x04 SAT_COUNT  0x05 ID
//   0x40 + k       COEF[k] (write only, shadow copy)
`timescale 1ns/1ps
module avmm_regs #(
    parameter int N_TAPS = 32,      // at most 192 with ADDR_W = 8
    parameter int COEF_W = 16,
    parameter int ADDR_W = 8
) (
    input  logic                     clk,
    input  logic                     rst_n,

    input  logic [ADDR_W-1:0]        avs_address,
    input  logic                     avs_read,
    output logic [31:0]              avs_readdata,
    input  logic                     avs_write,
    input  logic [31:0]              avs_writedata,

    input  logic                     sample_in,    // a sample was accepted
    input  logic                     sample_out,   // a sample was delivered
    input  logic                     saturated,    // an output was clamped
    input  logic                     apply_ok,     // safe to change coefficients

    output logic                     enable,
    output logic signed [COEF_W-1:0] coef [N_TAPS]
);
    localparam logic [31:0]       ID_VALUE  = 32'h0F1A_0001;
    localparam logic [ADDR_W-1:0] A_CTRL    = 'h00;
    localparam logic [ADDR_W-1:0] A_STATUS  = 'h01;
    localparam logic [ADDR_W-1:0] A_IN      = 'h02;
    localparam logic [ADDR_W-1:0] A_OUT     = 'h03;
    localparam logic [ADDR_W-1:0] A_SAT     = 'h04;
    localparam logic [ADDR_W-1:0] A_ID      = 'h05;
    localparam int                COEF_BASE = 'h40;

    logic signed [COEF_W-1:0] shadow [N_TAPS];
    logic                     swap_pending;
    logic                     bank;            // flips on every applied swap
    logic [31:0]              in_count, out_count, sat_count;

    logic ctrl_write, clear, swap_request, apply_swap;
    assign ctrl_write   = avs_write && avs_address == A_CTRL;
    assign clear        = ctrl_write && avs_writedata[1];
    assign swap_request = ctrl_write && avs_writedata[2];
    assign apply_swap   = swap_pending && apply_ok;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            enable       <= 1'b0;
            swap_pending <= 1'b0;
            bank         <= 1'b0;
            for (int k = 0; k < N_TAPS; k++) begin
                shadow[k] <= '0;
                coef[k]   <= '0;
            end
        end else begin
            if (ctrl_write)
                enable <= avs_writedata[0];

            for (int k = 0; k < N_TAPS; k++)
                if (avs_write && avs_address == ADDR_W'(COEF_BASE + k))
                    shadow[k] <= avs_writedata[COEF_W-1:0];

            if (apply_swap) begin
                for (int k = 0; k < N_TAPS; k++)
                    coef[k] <= shadow[k];
                bank <= !bank;
            end

            if (swap_request)
                swap_pending <= 1'b1;
            else if (apply_swap)
                swap_pending <= 1'b0;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_count  <= '0;
            out_count <= '0;
            sat_count <= '0;
        end else if (clear) begin
            in_count  <= '0;
            out_count <= '0;
            sat_count <= '0;
        end else begin
            in_count  <= in_count + 32'(sample_in);
            out_count <= out_count + 32'(sample_out);
            sat_count <= sat_count + 32'(saturated);
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            avs_readdata <= '0;
        end else if (avs_read) begin
            case (avs_address)
                A_CTRL:   avs_readdata <= 32'(enable);
                A_STATUS: avs_readdata <= 32'(bank);
                A_IN:     avs_readdata <= in_count;
                A_OUT:    avs_readdata <= out_count;
                A_SAT:    avs_readdata <= sat_count;
                A_ID:     avs_readdata <= ID_VALUE;
                default:  avs_readdata <= '0;
            endcase
        end
    end
endmodule
