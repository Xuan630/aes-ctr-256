// Prefix-in-packet (two-beat header):
// beat0 = Key[255:0]
// beat1 = IV[127:0] (LSBs), higher bits ignored
`timescale 1ns/1ps

module axis_packet_router #(
    parameter integer DATA_W = 256,
    parameter integer KEEP_W = DATA_W/8
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire [DATA_W-1:0]    s_tdata,
    input  wire [KEEP_W-1:0]    s_tkeep,
    input  wire                 s_tvalid,
    output wire                 s_tready,
    input  wire                 s_tlast,
    output wire                 meta_sof,
    output wire                 meta_eof,
    output wire [255:0]         meta_key,
    output wire [127:0]         meta_iv,
    output wire [DATA_W-1:0]    m_tdata,
    output wire [KEEP_W-1:0]    m_tkeep,
    output wire                 m_tvalid,
    input  wire                 m_tready,
    output wire                 m_tlast
);

    localparam S_IDLE = 2'd0;
    localparam S_KEY  = 2'd1;
    localparam S_IV   = 2'd2;
    localparam S_PAYL = 2'd3;

    reg [1:0] state_r, state_n;
    reg [255:0] key_r;
    reg [127:0] iv_r;
    reg sof_pulse_r;

    assign meta_key = key_r;
    assign meta_iv  = iv_r;
    assign meta_sof = sof_pulse_r;

    // Payload pass-through (header beats removed)
    reg               m_valid_r;
    reg [DATA_W-1:0]  m_data_r;
    reg [KEEP_W-1:0]  m_keep_r;
    reg               m_last_r;

    assign m_tvalid = m_valid_r;
    assign m_tdata  = m_data_r;
    assign m_tkeep  = m_keep_r;
    assign m_tlast  = m_last_r;

    // Input ready: accept first beat in KEY; follow downstream in PAYL
    assign s_tready = (state_r==S_KEY || state_r==S_IV) ? 1'b1 : (m_tready);
    assign meta_eof = (state_r==S_PAYL) && s_tvalid && s_tready && s_tlast;

    // State machine
    always @(*) begin
        state_n = state_r;
        case(state_r)
            S_IDLE: begin
                if (s_tvalid) state_n = S_KEY; // new packet starts
            end
            S_KEY: begin
                if (s_tvalid) state_n = S_IV; // key taken, go to IV
            end
            S_IV: begin
                if (s_tvalid) state_n = S_PAYL; // IV taken, go to payload
            end
            S_PAYL: begin
                if (s_tvalid && s_tready && s_tlast) state_n = S_IDLE;
            end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) state_r <= S_IDLE; else state_r <= state_n;
    end

    // Capture key and IV
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            key_r <= 256'd0;
            iv_r  <= 128'd0;
        end else begin
            if (state_r==S_KEY && s_tvalid) begin
                key_r <= s_tdata[255:0];
            end
            if (state_r==S_IV && s_tvalid) begin
                iv_r <= s_tdata[127:0];
            end
        end
    end

    // Generate SOF pulse on first payload beat (after IV)
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            sof_pulse_r <= 1'b0;
        end else begin
            sof_pulse_r <= (state_r==S_IV && s_tvalid); // next beat is payload start
        end
    end

    // Payload pass-through and handshake
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            m_valid_r <= 1'b0; m_data_r <= '0; m_keep_r <= '0; m_last_r <= 1'b0;
        end else begin
            if (state_r==S_PAYL) begin
                // pass-through: register one cycle
                if (s_tvalid && m_tready) begin
                    m_valid_r <= 1'b1;
                    m_data_r  <= s_tdata;
                    m_keep_r  <= s_tkeep;
                    m_last_r  <= s_tlast;
                end else if (m_tready) begin
                    m_valid_r <= 1'b0;
                end
            end else begin
                m_valid_r <= 1'b0;
            end
        end
    end

endmodule


