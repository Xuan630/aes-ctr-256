// CTR keystream generator: encrypt IV||counter into 128b blocks and pack to DATA_W
`timescale 1ns/1ps

module ctr_keystream_gen #(
    parameter integer DATA_W = 256,
    parameter integer LANES  = (DATA_W/128)
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 sof,
    input  wire                 eof,
    input  wire [127:0]         iv_in,
    input  wire [15*128-1:0]    round_key_bus,
    input  wire                 round_key_valid,
    // Handshake aligned with payload stream
    input  wire                 s_valid,
    output wire                 s_ready,
    input  wire [(DATA_W/8)-1:0]s_keep,
    input  wire                 s_last,
    output wire [DATA_W-1:0]    tdata,
    output wire [(DATA_W/8)-1:0]tkeep,
    output wire                 tvalid,
    input  wire                 tready,
    output wire                 tlast
);

    // 128-bit counter, increment as big integer
    reg [127:0] counter_r;
    wire        fire = s_valid & tready & round_key_valid; // one consumption per cycle
    wire [127:0] counter_next = counter_r + LANES[127:0]; // add lanes per cycle

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            counter_r <= 128'd0;
        end else if (sof) begin
            counter_r <= iv_in;
        end else if (fire) begin
            counter_r <= counter_next;
        end
    end

    // Per-lane counter value = base + i
    wire [127:0] lane_ctr   [0:LANES-1];
    wire [127:0] lane_ks    [0:LANES-1];
    wire         lane_ready [0:LANES-1];
    wire         lane_valid [0:LANES-1];

    genvar i;
    generate
        for(i=0;i<LANES;i=i+1) begin: G_LANES
            assign lane_ctr[i] = counter_r + i[127:0];
            aes256_core u_core (
                .clk(clk), .rst_n(rst_n),
                .in_valid (s_valid & round_key_valid),
                .in_ready (lane_ready[i]),
                .in_block (lane_ctr[i]),
                .round_key_bus(round_key_bus),
                .round_key_valid(round_key_valid),
                .out_valid(lane_valid[i]),
                .out_ready(tready),
                .out_block(lane_ks[i])
            );
            assign tdata[i*128 +: 128] = lane_ks[i];
        end
    endgenerate

    assign tkeep  = s_keep;
    assign tvalid = s_valid & round_key_valid; // align with payload
    assign tlast  = s_last;
    assign s_ready = tready; // simple same-speed consumption

endmodule


