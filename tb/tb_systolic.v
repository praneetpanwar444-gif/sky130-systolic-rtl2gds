`timescale 1ns/1ps
// Self-checking testbench. Works on the RTL and, with -DGATE, on the routed netlist.
module tb;
    localparam N = 4, W = 8, ACC = 20;
`ifndef TESTS
    `define TESTS 2000
`endif
`ifndef PIPE
    `define PIPE 0
`endif
    reg clk = 0, rst_n = 0, in_valid = 0;
    reg [N*W-1:0] a_col = 0, b_row = 0;
    wire in_ready, out_valid;
    wire [N*ACC-1:0] c_row;
    always #5 clk = ~clk;
`ifdef GATE
    systolic_top dut (
`else
    systolic_top #(.PIPE(`PIPE)) dut (
`endif
        .clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_ready(in_ready),
        .a_col(a_col), .b_row(b_row), .out_valid(out_valid), .c_row(c_row));

    reg signed [W-1:0] A [0:N-1][0:N-1], B [0:N-1][0:N-1];
    integer t, i, j, k, sum, errors = 0, checks = 0, seed = 1, wd;
    reg signed [ACC-1:0] got;

    function signed [W-1:0] pick(input integer mode);
        case (mode)
            0: pick = -128;
            1: pick = 127;
            2: pick = ($random(seed) & 1) ? -128 : 127;
            default: pick = $random(seed);
        endcase
    endfunction

    initial begin
        repeat (4) @(negedge clk); rst_n = 1;
        for (t = 0; t < `TESTS; t = t + 1) begin
            for (i = 0; i < N; i = i + 1) for (j = 0; j < N; j = j + 1) begin
                A[i][j] = pick(t < 3 ? t : (t % 10 == 0 ? 2 : 9));
                B[i][j] = pick(t < 3 ? (t == 1 ? 0 : t) : (t % 10 == 0 ? 2 : 9));
            end
            while (!in_ready) @(negedge clk);
            for (k = 0; k < N; k = k + 1) begin
                while ($random(seed) % 4 == 0) begin in_valid = 0; @(negedge clk); end
                in_valid = 1;
                for (i = 0; i < N; i = i + 1) begin
                    a_col[i*W +: W] = A[i][k]; b_row[i*W +: W] = B[k][i];
                end
                @(negedge clk);
            end
            in_valid = 0; a_col = $random(seed); b_row = $random(seed);
            wd = 0;
            while (out_valid !== 1'b1) begin
                @(negedge clk); wd = wd + 1;
                if (wd > 50) begin $display("FAIL: no output for test %0d", t); $finish; end
            end
            for (i = 0; i < N; i = i + 1) begin
                for (j = 0; j < N; j = j + 1) begin
                    sum = 0;
                    for (k = 0; k < N; k = k + 1) sum = sum + A[i][k] * B[k][j];
                    got = c_row[j*ACC +: ACC]; checks = checks + 1;
                    if (out_valid !== 1'b1 || got !== sum[ACC-1:0]) begin
                        errors = errors + 1;
                        if (errors < 6) $display("test %0d C[%0d][%0d] got %0d want %0d", t, i, j, got, sum);
                    end
                end
                @(negedge clk);
            end
        end
        $display("%s: %0d matrices, %0d values checked, %0d errors", errors ? "FAIL" : "PASS", t, checks, errors);
        $finish;
    end
endmodule
