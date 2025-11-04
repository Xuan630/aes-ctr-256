// Simple AXIS register slice (one-deep + pass-through handshake)
`timescale 1ns/1ps

module axis_register_slice #(
    parameter integer DATA_W = 256,
    parameter integer KEEP_W = DATA_W/8,
    parameter integer USER_W = 1
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire [DATA_W-1:0]    s_tdata,
    input  wire [KEEP_W-1:0]    s_tkeep,
    input  wire                 s_tvalid,
    output wire                 s_tready,
    input  wire                 s_tlast,
    input  wire [USER_W-1:0]    s_tuser,
    output wire [DATA_W-1:0]    m_tdata,
    output wire [KEEP_W-1:0]    m_tkeep,
    output wire                 m_tvalid,
    input  wire                 m_tready,
    output wire                 m_tlast,
    output wire [USER_W-1:0]    m_tuser
);

    reg [DATA_W-1:0]    r_data;
    reg [KEEP_W-1:0]    r_keep;
    reg                 r_valid;
    reg                 r_last;
    reg [USER_W-1:0]    r_user;

    assign s_tready = (~r_valid) | (m_tready);

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            r_valid <= 1'b0;
        end else if (s_tready && s_tvalid) begin
            r_valid <= 1'b1;
        end else if (m_tready && r_valid) begin
            r_valid <= 1'b0;
        end
    end

    always @(posedge clk) begin
        if (s_tready && s_tvalid) begin
            r_data <= s_tdata;
            r_keep <= s_tkeep;
            r_last <= s_tlast;
            r_user <= s_tuser;
        end
    end

    assign m_tdata  = r_data;
    assign m_tkeep  = r_keep;
    assign m_tvalid = r_valid;
    assign m_tlast  = r_last;
    assign m_tuser  = r_user;

endmodule


