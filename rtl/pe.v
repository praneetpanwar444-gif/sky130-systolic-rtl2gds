// One processing element of an output-stationary systolic array.
// a moves right, b moves down, the running sum stays here.
// PIPE picks where the pipeline register sits:
//   0  none: multiply and add in one cycle
//   1  after the full 8x8 multiplier
//   2  inside the multiplier: two 8x4 products are registered and the next stage
//      adds both to the sum. Same latency as 1, but the stages are better balanced.
module pe #(parameter W = 8, ACC = 20, PIPE = 0) (
    input  wire                  clk, rst_n,
    input  wire                  v_in, first_in,
    input  wire signed [W-1:0]   a_in, b_in,
    output reg                   v_out, first_out,
    output reg  signed [W-1:0]   a_out, b_out,
    output reg  signed [ACC-1:0] acc
);
    localparam H = W/2;
    wire signed [ACC-1:0] m0, m1;     // what gets added to the running sum
    wire                  mv, mf;     // sum is valid / this is the first term

    generate if (PIPE == 2) begin : g_split
        reg signed [W+H:0]   lo_q;    // a * low half of b (unsigned)
        reg signed [W+H-1:0] hi_q;    // a * high half of b (signed)
        reg                  v_q, f_q;
        always @(posedge clk or negedge rst_n)
            if (!rst_n) begin v_q <= 1'b0; f_q <= 1'b0; lo_q <= 0; hi_q <= 0; end
            else begin
                v_q  <= v_in; f_q <= first_in;
                lo_q <= a_in * $signed({1'b0, b_in[H-1:0]});
                hi_q <= a_in * $signed(b_in[W-1:H]);
            end
        assign m0 = {{(ACC-W-H-1){lo_q[W+H]}}, lo_q};
        assign m1 = {{(ACC-W-2*H){hi_q[W+H-1]}}, hi_q, {H{1'b0}}};
        assign mv = v_q; assign mf = f_q;
    end else begin : g_full
        wire signed [2*W-1:0] prod = a_in * b_in;
        wire signed [2*W-1:0] p;
        if (PIPE == 1) begin : g_reg
            reg signed [2*W-1:0] prod_q;
            reg                  v_q, f_q;
            always @(posedge clk or negedge rst_n)
                if (!rst_n) begin v_q <= 1'b0; f_q <= 1'b0; prod_q <= 0; end
                else        begin v_q <= v_in; f_q <= first_in; prod_q <= prod; end
            assign p = prod_q; assign mv = v_q; assign mf = f_q;
        end else begin : g_comb
            assign p = prod; assign mv = v_in; assign mf = first_in;
        end
        assign m0 = {{(ACC-2*W){p[2*W-1]}}, p};
        assign m1 = {ACC{1'b0}};
    end endgenerate

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            v_out <= 1'b0; first_out <= 1'b0; a_out <= 0; b_out <= 0; acc <= 0;
        end else begin
            v_out <= v_in; first_out <= first_in; a_out <= a_in; b_out <= b_in;
            if (mv) acc <= (mf ? {ACC{1'b0}} : acc) + m0 + m1;
        end
endmodule
