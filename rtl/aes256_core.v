// AES-256 加密核心（ECB 128b）
// 说明：为尽快打通功能，本版采用单拍组合计算全部 14 轮，时序可能较紧，后续可按轮做流水分段。
`timescale 1ns/1ps

module aes256_core (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         in_valid,
    output wire         in_ready,
    input  wire [127:0] in_block,
    // 传入展开后的轮密钥总线：15*128b，rk[0]..rk[14]
    input  wire [15*128-1:0] round_key_bus,
    input  wire         round_key_valid,
    output reg          out_valid,
    input  wire         out_ready,
    output reg  [127:0] out_block
);
    // 握手：组合实现，一拍完成；ready 直接跟随 out_ready
    assign in_ready = out_ready;

    // ========== AES 基础函数 ==========
    function [7:0] sbox;
        input [7:0] a;
        begin
            case (a)
                8'h00: sbox=8'h63; 8'h01: sbox=8'h7c; 8'h02: sbox=8'h77; 8'h03: sbox=8'h7b;
                8'h04: sbox=8'hf2; 8'h05: sbox=8'h6b; 8'h06: sbox=8'h6f; 8'h07: sbox=8'hc5;
                8'h08: sbox=8'h30; 8'h09: sbox=8'h01; 8'h0a: sbox=8'h67; 8'h0b: sbox=8'h2b;
                8'h0c: sbox=8'hfe; 8'h0d: sbox=8'hd7; 8'h0e: sbox=8'hab; 8'h0f: sbox=8'h76;
                8'h10: sbox=8'hca; 8'h11: sbox=8'h82; 8'h12: sbox=8'hc9; 8'h13: sbox=8'h7d;
                8'h14: sbox=8'hfa; 8'h15: sbox=8'h59; 8'h16: sbox=8'h47; 8'h17: sbox=8'hf0;
                8'h18: sbox=8'had; 8'h19: sbox=8'hd4; 8'h1a: sbox=8'ha2; 8'h1b: sbox=8'haf;
                8'h1c: sbox=8'h9c; 8'h1d: sbox=8'ha4; 8'h1e: sbox=8'h72; 8'h1f: sbox=8'hc0;
                8'h20: sbox=8'hb7; 8'h21: sbox=8'hfd; 8'h22: sbox=8'h93; 8'h23: sbox=8'h26;
                8'h24: sbox=8'h36; 8'h25: sbox=8'h3f; 8'h26: sbox=8'hf7; 8'h27: sbox=8'hcc;
                8'h28: sbox=8'h34; 8'h29: sbox=8'ha5; 8'h2a: sbox=8'he5; 8'h2b: sbox=8'hf1;
                8'h2c: sbox=8'h71; 8'h2d: sbox=8'hd8; 8'h2e: sbox=8'h31; 8'h2f: sbox=8'h15;
                8'h30: sbox=8'h04; 8'h31: sbox=8'hc7; 8'h32: sbox=8'h23; 8'h33: sbox=8'hc3;
                8'h34: sbox=8'h18; 8'h35: sbox=8'h96; 8'h36: sbox=8'h05; 8'h37: sbox=8'h9a;
                8'h38: sbox=8'h07; 8'h39: sbox=8'h12; 8'h3a: sbox=8'h80; 8'h3b: sbox=8'he2;
                8'h3c: sbox=8'heb; 8'h3d: sbox=8'h27; 8'h3e: sbox=8'hb2; 8'h3f: sbox=8'h75;
                8'h40: sbox=8'h09; 8'h41: sbox=8'h83; 8'h42: sbox=8'h2c; 8'h43: sbox=8'h1a;
                8'h44: sbox=8'h1b; 8'h45: sbox=8'h6e; 8'h46: sbox=8'h5a; 8'h47: sbox=8'ha0;
                8'h48: sbox=8'h52; 8'h49: sbox=8'h3b; 8'h4a: sbox=8'hd6; 8'h4b: sbox=8'hb3;
                8'h4c: sbox=8'h29; 8'h4d: sbox=8'he3; 8'h4e: sbox=8'h2f; 8'h4f: sbox=8'h84;
                8'h50: sbox=8'h53; 8'h51: sbox=8'hd1; 8'h52: sbox=8'h00; 8'h53: sbox=8'hed;
                8'h54: sbox=8'h20; 8'h55: sbox=8'hfc; 8'h56: sbox=8'hb1; 8'h57: sbox=8'h5b;
                8'h58: sbox=8'h6a; 8'h59: sbox=8'hcb; 8'h5a: sbox=8'hbe; 8'h5b: sbox=8'h39;
                8'h5c: sbox=8'h4a; 8'h5d: sbox=8'h4c; 8'h5e: sbox=8'h58; 8'h5f: sbox=8'hcf;
                8'h60: sbox=8'hd0; 8'h61: sbox=8'hef; 8'h62: sbox=8'haa; 8'h63: sbox=8'hfb;
                8'h64: sbox=8'h43; 8'h65: sbox=8'h4d; 8'h66: sbox=8'h33; 8'h67: sbox=8'h85;
                8'h68: sbox=8'h45; 8'h69: sbox=8'hf9; 8'h6a: sbox=8'h02; 8'h6b: sbox=8'h7f;
                8'h6c: sbox=8'h50; 8'h6d: sbox=8'h3c; 8'h6e: sbox=8'h9f; 8'h6f: sbox=8'ha8;
                8'h70: sbox=8'h51; 8'h71: sbox=8'ha3; 8'h72: sbox=8'h40; 8'h73: sbox=8'h8f;
                8'h74: sbox=8'h92; 8'h75: sbox=8'h9d; 8'h76: sbox=8'h38; 8'h77: sbox=8'hf5;
                8'h78: sbox=8'hbc; 8'h79: sbox=8'hb6; 8'h7a: sbox=8'hda; 8'h7b: sbox=8'h21;
                8'h7c: sbox=8'h10; 8'h7d: sbox=8'hff; 8'h7e: sbox=8'hf3; 8'h7f: sbox=8'hd2;
                8'h80: sbox=8'hcd; 8'h81: sbox=8'h0c; 8'h82: sbox=8'h13; 8'h83: sbox=8'hec;
                8'h84: sbox=8'h5f; 8'h85: sbox=8'h97; 8'h86: sbox=8'h44; 8'h87: sbox=8'h17;
                8'h88: sbox=8'hc4; 8'h89: sbox=8'ha7; 8'h8a: sbox=8'h7e; 8'h8b: sbox=8'h3d;
                8'h8c: sbox=8'h64; 8'h8d: sbox=8'h5d; 8'h8e: sbox=8'h19; 8'h8f: sbox=8'h73;
                8'h90: sbox=8'h60; 8'h91: sbox=8'h81; 8'h92: sbox=8'h4f; 8'h93: sbox=8'hdc;
                8'h94: sbox=8'h22; 8'h95: sbox=8'h2a; 8'h96: sbox=8'h90; 8'h97: sbox=8'h88;
                8'h98: sbox=8'h46; 8'h99: sbox=8'hee; 8'h9a: sbox=8'hb8; 8'h9b: sbox=8'h14;
                8'h9c: sbox=8'hde; 8'h9d: sbox=8'h5e; 8'h9e: sbox=8'h0b; 8'h9f: sbox=8'hdb;
                8'ha0: sbox=8'he0; 8'ha1: sbox=8'h32; 8'ha2: sbox=8'h3a; 8'ha3: sbox=8'h0a;
                8'ha4: sbox=8'h49; 8'ha5: sbox=8'h06; 8'ha6: sbox=8'h24; 8'ha7: sbox=8'h5c;
                8'ha8: sbox=8'hc2; 8'ha9: sbox=8'hd3; 8'haa: sbox=8'hac; 8'hab: sbox=8'h62;
                8'hac: sbox=8'h91; 8'had: sbox=8'h95; 8'hae: sbox=8'he4; 8'haf: sbox=8'h79;
                8'hb0: sbox=8'he7; 8'hb1: sbox=8'hc8; 8'hb2: sbox=8'h37; 8'hb3: sbox=8'h6d;
                8'hb4: sbox=8'h8d; 8'hb5: sbox=8'hd5; 8'hb6: sbox=8'h4e; 8'hb7: sbox=8'ha9;
                8'hb8: sbox=8'h6c; 8'hb9: sbox=8'h56; 8'hba: sbox=8'hf4; 8'hbb: sbox=8'hea;
                8'hbc: sbox=8'h65; 8'hbd: sbox=8'h7a; 8'hbe: sbox=8'hae; 8'hbf: sbox=8'h08;
                8'hc0: sbox=8'hba; 8'hc1: sbox=8'h78; 8'hc2: sbox=8'h25; 8'hc3: sbox=8'h2e;
                8'hc4: sbox=8'h1c; 8'hc5: sbox=8'ha6; 8'hc6: sbox=8'hb4; 8'hc7: sbox=8'hc6;
                8'hc8: sbox=8'he8; 8'hc9: sbox=8'hdd; 8'hca: sbox=8'h74; 8'hcb: sbox=8'h1f;
                8'hcc: sbox=8'h4b; 8'hcd: sbox=8'hbd; 8'hce: sbox=8'h8b; 8'hcf: sbox=8'h8a;
                8'hd0: sbox=8'h70; 8'hd1: sbox=8'h3e; 8'hd2: sbox=8'hb5; 8'hd3: sbox=8'h66;
                8'hd4: sbox=8'h48; 8'hd5: sbox=8'h03; 8'hd6: sbox=8'hf6; 8'hd7: sbox=8'h0e;
                8'hd8: sbox=8'h61; 8'hd9: sbox=8'h35; 8'hda: sbox=8'h57; 8'hdb: sbox=8'hb9;
                8'hdc: sbox=8'h86; 8'hdd: sbox=8'hc1; 8'hde: sbox=8'h1d; 8'hdf: sbox=8'h9e;
                8'he0: sbox=8'he1; 8'he1: sbox=8'hf8; 8'he2: sbox=8'h98; 8'he3: sbox=8'h11;
                8'he4: sbox=8'h69; 8'he5: sbox=8'hd9; 8'he6: sbox=8'h8e; 8'he7: sbox=8'h94;
                8'he8: sbox=8'h9b; 8'he9: sbox=8'h1e; 8'hea: sbox=8'h87; 8'heb: sbox=8'he9;
                8'hec: sbox=8'hce; 8'hed: sbox=8'h55; 8'hee: sbox=8'h28; 8'hef: sbox=8'hdf;
                8'hf0: sbox=8'h8c; 8'hf1: sbox=8'ha1; 8'hf2: sbox=8'h89; 8'hf3: sbox=8'h0d;
                8'hf4: sbox=8'hbf; 8'hf5: sbox=8'he6; 8'hf6: sbox=8'h42; 8'hf7: sbox=8'h68;
                8'hf8: sbox=8'h41; 8'hf9: sbox=8'h99; 8'hfa: sbox=8'h2d; 8'hfb: sbox=8'h0f;
                8'hfc: sbox=8'hb0; 8'hfd: sbox=8'h54; 8'hfe: sbox=8'hbb; 8'hff: sbox=8'h16;
            endcase
        end
    endfunction

    function [31:0] subword;
        input [31:0] w; begin
            subword = {sbox(w[23:16]), sbox(w[15:8]), sbox(w[7:0]), sbox(w[31:24])};
        end
    endfunction

    function [31:0] rotword;
        input [31:0] w; begin
            rotword = {w[23:0], w[31:24]};
        end
    endfunction

    function [7:0] xtime;
        input [7:0] b; begin
            xtime = {b[6:0],1'b0} ^ (8'h1b & {8{b[7]}});
        end
    endfunction

    function [31:0] mixw;
        input [31:0] w; reg [7:0] a0,a1,a2,a3; reg [7:0] r0,r1,r2,r3;
        begin
            {a0,a1,a2,a3} = w;
            r0 = xtime(a0) ^ (xtime(a1)^a1) ^ a2 ^ a3;
            r1 = a0 ^ xtime(a1) ^ (xtime(a2)^a2) ^ a3;
            r2 = a0 ^ a1 ^ xtime(a2) ^ (xtime(a3)^a3);
            r3 = (xtime(a0)^a0) ^ a1 ^ a2 ^ xtime(a3);
            mixw = {r0,r1,r2,r3};
        end
    endfunction

    function [127:0] subbytes_shiftrows;
        input [127:0] s; reg [7:0] b[0:15]; reg [7:0] o[0:15]; integer i;
        begin
            for(i=0;i<16;i=i+1) b[i]=s[8*(15-i)+:8];
            // SubBytes
            for(i=0;i<16;i=i+1) b[i]=sbox(b[i]);
            // ShiftRows (行内左移 0,1,2,3)
            o[0]=b[0]; o[1]=b[5]; o[2]=b[10]; o[3]=b[15];
            o[4]=b[4]; o[5]=b[9]; o[6]=b[14]; o[7]=b[3];
            o[8]=b[8]; o[9]=b[13]; o[10]=b[2]; o[11]=b[7];
            o[12]=b[12]; o[13]=b[1]; o[14]=b[6]; o[15]=b[11];
            subbytes_shiftrows = {o[0],o[1],o[2],o[3],o[4],o[5],o[6],o[7],o[8],o[9],o[10],o[11],o[12],o[13],o[14],o[15]};
        end
    endfunction

    function [127:0] mixcolumns;
        input [127:0] s; reg [31:0] c0,c1,c2,c3; begin
            {c0,c1,c2,c3} = s;
            mixcolumns = {mixw(c0),mixw(c1),mixw(c2),mixw(c3)};
        end
    endfunction

    // Rcon
    function [31:0] rcon;
        input integer i; reg [7:0] rc; integer k; begin
            rc = 8'h01;
            for(k=1;k<i;k=k+1) rc = xtime(rc);
            rcon = {rc,8'h00,8'h00,8'h00};
        end
    endfunction

    // 生成 AES-256 轮密钥（W0..W59，4字为一轮；初始 AddRoundKey 用 K0..K3）
    function [14:0][127:0] expand_keys_256;
        input [255:0] key256; integer i; reg [31:0] w[0:59]; reg [14:0][127:0] rk;
        begin
            // 初始 8 字（256b）
            {w[0],w[1],w[2],w[3],w[4],w[5],w[6],w[7]} = key256;
            for (i=8; i<60; i=i+1) begin
                if (i%8==0) begin
                    w[i] = w[i-8] ^ subword(rotword(w[i-1])) ^ rcon(i/8);
                end else if (i%8==4) begin
                    w[i] = w[i-8] ^ subword(w[i-1]);
                end else begin
                    w[i] = w[i-8] ^ w[i-1];
                end
            end
            // 生成 15 组 128-bit：第0组为初始 AddRoundKey，后续 14 轮
            rk[0]  = {w[0],w[1],w[2],w[3]};
            rk[1]  = {w[4],w[5],w[6],w[7]};
            rk[2]  = {w[8],w[9],w[10],w[11]};
            rk[3]  = {w[12],w[13],w[14],w[15]};
            rk[4]  = {w[16],w[17],w[18],w[19]};
            rk[5]  = {w[20],w[21],w[22],w[23]};
            rk[6]  = {w[24],w[25],w[26],w[27]};
            rk[7]  = {w[28],w[29],w[30],w[31]};
            rk[8]  = {w[32],w[33],w[34],w[35]};
            rk[9]  = {w[36],w[37],w[38],w[39]};
            rk[10] = {w[40],w[41],w[42],w[43]};
            rk[11] = {w[44],w[45],w[46],w[47]};
            rk[12] = {w[48],w[49],w[50],w[51]};
            rk[13] = {w[52],w[53],w[54],w[55]};
            rk[14] = {w[56],w[57],w[58],w[59]};
            expand_keys_256 = rk;
        end
    endfunction

    // 组合路径：一拍计算 14 轮（使用预展开的 rk）
    reg [127:0] ctext_comb;
    reg         cvalid_comb;
    integer     j;
    always @(*) begin
        // 变量声明必须在 always 块开始处
        reg automatic [14:0][127:0] rk;
        reg automatic [127:0] st;
        
        cvalid_comb = in_valid & round_key_valid;
        if (!cvalid_comb) begin
            ctext_comb = 128'd0;
        end else begin
            // 解包 rk 总线（总线高位存放 rk[0]）
            for (j=0; j<15; j=j+1) begin
                rk[j] = round_key_bus[(15-j)*128-1 -: 128];
            end
            st = in_block ^ rk[0];
            // 前 13 轮：SubBytes+ShiftRows+MixColumns+AddRoundKey
            for (j=1; j<14; j=j+1) begin
                st = mixcolumns(subbytes_shiftrows(st)) ^ rk[j];
            end
            // 最后一轮：无 MixColumns
            st = subbytes_shiftrows(st) ^ rk[14];
            ctext_comb = st;
        end
    end

    // 寄存输出（与 out_ready 同步）
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            out_valid <= 1'b0;
            out_block <= 128'd0;
        end else if (out_ready) begin
            out_valid <= cvalid_comb;
            out_block <= ctext_comb;
        end
    end

endmodule


