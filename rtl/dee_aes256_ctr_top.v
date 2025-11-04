// DEE-AES256-CTR Top-Level
// Synthesizable Verilog-2001 top skeleton

`timescale 1ns/1ps

module dee_aes256_ctr_top #(
    parameter integer DATA_W = 256,   // AXIS data width, prefer multiple of 256
    parameter integer KEEP_W = DATA_W/8,
    parameter integer USE_APB = 1     // 1: APB，0: AXI4-Lite（留扩展）
)(
    input  wire                     clk,
    input  wire                     rst_n,

    // AXI4-Stream Slave (input)
    input  wire [DATA_W-1:0]        s_axis_tdata,
    input  wire [KEEP_W-1:0]        s_axis_tkeep,
    input  wire                     s_axis_tvalid,
    output wire                     s_axis_tready,
    input  wire                     s_axis_tlast,
    

    // AXI4-Stream Master (output)
    output wire [DATA_W-1:0]        m_axis_tdata,
    output wire [KEEP_W-1:0]        m_axis_tkeep,
    output wire                     m_axis_tvalid,
    input  wire                     m_axis_tready,
    output wire                     m_axis_tlast,
    

    // APB control (simple)
    input  wire                     pclk,
    input  wire                     presetn,
    input  wire [15:0]              paddr,
    input  wire                     psel,
    input  wire                     penable,
    input  wire                     pwrite,
    input  wire [31:0]              pwdata,
    output wire [31:0]              prdata,
    output wire                     pready,
    output wire                     pslverr
);

    // Control and status
    wire        cfg_enable;
    wire        cfg_loopback_en;
    wire [3:0]  cfg_parallel_lanes; // parallel lanes = DATA_W/128

    apb_regs u_apb_regs (
        .pclk      (pclk),
        .presetn   (presetn),
        .paddr     (paddr),
        .psel      (psel),
        .penable   (penable),
        .pwrite    (pwrite),
        .pwdata    (pwdata),
        .prdata    (prdata),
        .pready    (pready),
        .pslverr   (pslverr),
        .cfg_enable      (cfg_enable),
        .cfg_loopback_en (cfg_loopback_en),
        .cfg_parallel_lanes(cfg_parallel_lanes)
    );

    // Ingress AXIS after input register slice
    wire [DATA_W-1:0]  din_tdata;
    wire [KEEP_W-1:0]  din_tkeep;
    wire               din_tvalid;
    wire               din_tready;
    wire               din_tlast;

    // Simple register slice (optional)
    axis_register_slice #(
        .DATA_W (DATA_W),
        .KEEP_W (KEEP_W),
        .USER_W (1)
    ) u_axis_slice_in (
        .clk    (clk),
        .rst_n  (rst_n),
        .s_tdata(s_axis_tdata),
        .s_tkeep(s_axis_tkeep),
        .s_tvalid(s_axis_tvalid),
        .s_tready(s_axis_tready),
        .s_tlast(s_axis_tlast),
        .s_tuser(1'b0),
        .m_tdata(din_tdata),
        .m_tkeep(din_tkeep),
        .m_tvalid(din_tvalid),
        .m_tready(din_tready),
        .m_tlast(din_tlast),
        .m_tuser()
    );

    // Parse packet: first beat is Key; output payload stream
    wire               meta_sof;
    wire               meta_eof;
    wire [255:0]       meta_key;
    wire [127:0]       meta_iv;
    wire [DATA_W-1:0]  pay_tdata;
    wire [KEEP_W-1:0]  pay_tkeep;
    wire               pay_tvalid;
    wire               pay_tready;
    wire               pay_tlast;

    axis_packet_router #(
        .DATA_W (DATA_W),
        .KEEP_W (KEEP_W)
    ) u_pkt (
        .clk    (clk),
        .rst_n  (rst_n),
        .s_tdata(din_tdata),
        .s_tkeep(din_tkeep),
        .s_tvalid(din_tvalid),
        .s_tready(din_tready),
        .s_tlast(din_tlast),
        .meta_sof(meta_sof),
        .meta_eof(meta_eof),
        .meta_key(meta_key),
        .meta_iv (meta_iv),
        .m_tdata (pay_tdata),
        .m_tkeep (pay_tkeep),
        .m_tvalid(pay_tvalid),
        .m_tready(pay_tready),
        .m_tlast (pay_tlast)
    );

    // Key expansion and CTR keystream
    wire [15*128-1:0] round_key_bus;
    wire         round_key_valid;

    aes_key_expand_256 u_keyexp (
        .clk    (clk),
        .rst_n  (rst_n),
        .load   (meta_sof),
        .key_in (meta_key),
        .round_key_bus(round_key_bus),
        .round_key_valid(round_key_valid)
    );

    wire [DATA_W-1:0]  ks_tdata;
    wire [KEEP_W-1:0]  ks_tkeep;
    wire               ks_tvalid;
    wire               ks_tready;
    wire               ks_tlast;

    ctr_keystream_gen #(
        .DATA_W (DATA_W)
    ) u_ctr (
        .clk    (clk),
        .rst_n  (rst_n),
        .sof    (meta_sof),
        .eof    (meta_eof),
        .iv_in  (meta_iv),
        .round_key_bus(round_key_bus),
        .round_key_valid(round_key_valid),
        // Align handshake with payload stream
        .s_valid(pay_tvalid),
        .s_ready(pay_tready),
        .s_keep (pay_tkeep),
        .s_last (pay_tlast),
        .tdata  (ks_tdata),
        .tkeep  (ks_tkeep),
        .tvalid (ks_tvalid),
        .tready (ks_tready),
        .tlast  (ks_tlast)
    );

    // XOR mixer: payload XOR keystream
    wire [DATA_W-1:0]  mix_tdata;
    wire [KEEP_W-1:0]  mix_tkeep;
    wire               mix_tvalid;
    wire               mix_tready;
    wire               mix_tlast;

    assign mix_tvalid = pay_tvalid & ks_tvalid & cfg_enable;
    assign pay_tready = ks_tvalid & mix_tready; // simple single-cycle alignment
    assign ks_tready  = pay_tvalid & mix_tready;
    assign mix_tlast  = pay_tlast; // align with payload
    assign mix_tkeep  = pay_tkeep;
    assign mix_tdata  = pay_tdata ^ ks_tdata; // CTR: C = P ^ E(K, IV||ctr)

    // Loopback placeholder (not used now)
    wire [DATA_W-1:0]  out_tdata  = mix_tdata;
    wire [KEEP_W-1:0]  out_tkeep  = mix_tkeep;
    wire               out_tvalid = mix_tvalid;
    wire               out_tlast  = mix_tlast;

    axis_register_slice #(
        .DATA_W (DATA_W),
        .KEEP_W (KEEP_W),
        .USER_W (1)
    ) u_axis_slice_out (
        .clk    (clk),
        .rst_n  (rst_n),
        .s_tdata(out_tdata),
        .s_tkeep(out_tkeep),
        .s_tvalid(out_tvalid),
        .s_tready(m_axis_tready),
        .s_tlast(out_tlast),
        .s_tuser(1'b0),
        .m_tdata(m_axis_tdata),
        .m_tkeep(m_axis_tkeep),
        .m_tvalid(m_axis_tvalid),
        .m_tready(),
        .m_tlast(m_axis_tlast),
        .m_tuser()
    );

endmodule


