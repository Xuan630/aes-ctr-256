// Simple APB registers: enable, loopback flag, parallel lanes, IV
`timescale 1ns/1ps

module apb_regs (
    input  wire         pclk,
    input  wire         presetn,
    input  wire [15:0]  paddr,
    input  wire         psel,
    input  wire         penable,
    input  wire         pwrite,
    input  wire [31:0]  pwdata,
    output reg  [31:0]  prdata,
    output wire         pready,
    output wire         pslverr,
    output reg          cfg_enable,
    output reg          cfg_loopback_en,
    output reg  [3:0]   cfg_parallel_lanes,
    // 128-bit IV register
    output reg  [127:0] cfg_iv
);

    assign pready  = 1'b1;
    assign pslverr = 1'b0;

    // Address map:
    // 0x00: {29'h0, loopback_en, enable, 0}
    // 0x04: {28'h0, parallel_lanes[3:0]}
    // 0x10..0x1C: IV[127:0] written by 32-bit words (0x10 low 31:0 ...)

    always @(posedge pclk or negedge presetn) begin
        if(!presetn) begin
            cfg_enable         <= 1'b0;
            cfg_loopback_en    <= 1'b0;
            cfg_parallel_lanes <= 4'd2; // default 2 lanes (256b)
            cfg_iv             <= 128'd0;
        end else if (psel && penable && pwrite) begin
            case (paddr[5:2])
                4'h0: begin
                    cfg_enable      <= pwdata[1];
                    cfg_loopback_en <= pwdata[2];
                end
                4'h1: begin
                    cfg_parallel_lanes <= pwdata[3:0];
                end
                4'h4: cfg_iv[31:0]    <= pwdata;
                4'h5: cfg_iv[63:32]   <= pwdata;
                4'h6: cfg_iv[95:64]   <= pwdata;
                4'h7: cfg_iv[127:96]  <= pwdata;
            endcase
        end
    end

    always @(*) begin
        case (paddr[5:2])
            4'h0: prdata = {29'h0, cfg_loopback_en, cfg_enable, 1'b0};
            4'h1: prdata = {28'h0, cfg_parallel_lanes};
            4'h4: prdata = cfg_iv[31:0];
            4'h5: prdata = cfg_iv[63:32];
            4'h6: prdata = cfg_iv[95:64];
            4'h7: prdata = cfg_iv[127:96];
            default: prdata = 32'h0;
        endcase
    end

endmodule


