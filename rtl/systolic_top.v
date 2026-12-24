// N x N signed matrix multiplier, C = A * B.
// Send N beats while in_ready is high: beat k carries column k of A and row k of B.
// C comes back one row per cycle on c_row while out_valid is high.
module systolic_top #(parameter N = 4, W = 8, ACC = 20, PIPE = 0) (
    input  wire             clk, rst_n,
    input  wire             in_valid,
    output wire             in_ready,
    input  wire [N*W-1:0]   a_col,
    input  wire [N*W-1:0]   b_row,
    output reg              out_valid,
    output reg  [N*ACC-1:0] c_row
);
    localparam LOAD = 2'd0, DRAIN = 2'd1, SEND = 2'd2;
    localparam WAIT = 2*N - 2 + (PIPE != 0);   // cycles until the last PE has its result
    reg [1:0] state;
    reg [3:0] cnt;
    wire beat = in_valid && in_ready;
    assign in_ready = (state == LOAD);

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin state <= LOAD; cnt <= 0; end
        else case (state)
            LOAD:  if (beat) begin
                       if (cnt == N-1) begin state <= DRAIN; cnt <= 0; end
                       else cnt <= cnt + 1'b1;
                   end
            DRAIN: if (cnt == WAIT) begin state <= SEND; cnt <= 0; end
                   else cnt <= cnt + 1'b1;
            SEND:  if (cnt == N-1) begin state <= LOAD; cnt <= 0; end
                   else cnt <= cnt + 1'b1;
            default: begin state <= LOAD; cnt <= 0; end
        endcase

    // h* wires run left to right, vb runs top to bottom
    wire signed [W-1:0]   ha [0:N-1][0:N];
    wire                  hv [0:N-1][0:N];
    wire                  hf [0:N-1][0:N];
    wire signed [W-1:0]   vb [0:N][0:N-1];
    wire signed [ACC-1:0] acc[0:N-1][0:N-1];

    genvar i, j;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_skew
            // Row i of A and column i of B both enter i cycles late.
            reg [(i+1)*(2*W+2)-1:0] sr;
            wire [2*W+1:0] din = {beat, beat && (cnt == 0), a_col[i*W +: W], b_row[i*W +: W]};
            wire [2*W+1:0] dout = sr[i*(2*W+2) +: (2*W+2)];
            if (i == 0) begin : g0
                always @(posedge clk or negedge rst_n)
                    if (!rst_n) sr <= 0; else sr <= din;
            end else begin : gn
                always @(posedge clk or negedge rst_n)
                    if (!rst_n) sr <= 0; else sr <= {sr[i*(2*W+2)-1:0], din};
            end
            assign {hv[i][0], hf[i][0], ha[i][0], vb[0][i]} = dout;
        end
        for (i = 0; i < N; i = i + 1) begin : g_row
            for (j = 0; j < N; j = j + 1) begin : g_col
                pe #(.W(W), .ACC(ACC), .PIPE(PIPE)) u_pe (
                    .clk(clk), .rst_n(rst_n),
                    .v_in(hv[i][j]),    .first_in(hf[i][j]),
                    .a_in(ha[i][j]),    .b_in(vb[i][j]),
                    .v_out(hv[i][j+1]), .first_out(hf[i][j+1]),
                    .a_out(ha[i][j+1]), .b_out(vb[i+1][j]),
                    .acc(acc[i][j]));
            end
        end
    endgenerate

    wire [N*N*ACC-1:0] flat;
    generate for (i = 0; i < N; i = i + 1) begin : g_fr
        for (j = 0; j < N; j = j + 1) begin : g_fc
            assign flat[(i*N+j)*ACC +: ACC] = acc[i][j];
        end
    end endgenerate

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin out_valid <= 1'b0; c_row <= 0; end
        else begin
            out_valid <= (state == SEND);
            if (state == SEND) c_row <= flat[cnt[1:0]*N*ACC +: N*ACC];
        end
endmodule
