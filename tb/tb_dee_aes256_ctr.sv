`timescale 1ns/1ps

module tb_dee_aes256_ctr;
    localparam int DATA_W = 256;
    localparam int KEEP_W = DATA_W/8;
    localparam int USER_W = 1;

    reg  clk, rst_n;
    initial begin clk=0; forever #1 clk=~clk; end // example 500 MHz
    initial begin rst_n=0; #20 rst_n=1; end

    // APB clock
    reg  pclk, presetn; initial begin pclk=0; forever #5 pclk=~pclk; end
    initial begin presetn=0; #40 presetn=1; end

    // DUT IO
    reg  [DATA_W-1:0] s_tdata;
    reg  [KEEP_W-1:0] s_tkeep;
    reg               s_tvalid;
    wire              s_tready;
    reg               s_tlast;
    reg  [USER_W-1:0] s_tuser;

    wire [DATA_W-1:0] m_tdata;
    wire [KEEP_W-1:0] m_tkeep;
    wire              m_tvalid;
    reg               m_tready;
    wire              m_tlast;
    wire [USER_W-1:0] m_tuser;

    // APB
    reg  [15:0] paddr; reg psel, penable, pwrite; reg [31:0] pwdata; wire [31:0] prdata; wire pready, pslverr;

    dee_aes256_ctr_top #(.DATA_W(DATA_W)) dut (
        .clk(clk), .rst_n(rst_n),
        .s_axis_tdata(s_tdata), .s_axis_tkeep(s_tkeep), .s_axis_tvalid(s_tvalid), .s_axis_tready(s_tready), .s_axis_tlast(s_tlast),
        .m_axis_tdata(m_tdata), .m_axis_tkeep(m_tkeep), .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready), .m_axis_tlast(m_tlast),
        .pclk(pclk), .presetn(presetn), .paddr(paddr), .psel(psel), .penable(penable), .pwrite(pwrite), .pwdata(pwdata), .prdata(prdata), .pready(pready), .pslverr(pslverr)
    );

    // Simple APB write task
    task apb_write(input [15:0] addr, input [31:0] data);
        begin
            @(negedge pclk); paddr<=addr; pwdata<=data; psel<=1; pwrite<=1; penable<=0;
            @(negedge pclk); penable<=1;
            @(negedge pclk); psel<=0; pwrite<=0; penable<=0;
        end
    endtask

    // Stimulus
    initial begin
        s_tdata  = '0; s_tkeep = {KEEP_W{1'b0}}; s_tvalid=0; s_tlast=0; s_tuser='0; m_tready=1;
        paddr=0; psel=0; penable=0; pwrite=0; pwdata=0;

        @(posedge presetn); @(posedge rst_n);
        // enable core (IV will be in header beat1)
        apb_write(16'h0, 32'h0000_0002); // enable=1

        // send one packet: beat0=key, beat1=iv, then payload
        @(negedge clk);
        // beat0: key
        s_tdata  = 256'h603deb1015ca71be2b73aef0857d7781_1f352c073b6108d72d9810a30914dff4;
        s_tlast  = 1'b0;
        s_tvalid = 1'b1;
        wait(s_tready);
        @(negedge clk);
        // beat1: iv (f0..ff per NIST vector)
        s_tdata[127:0]   = 128'hf0f1f2f3f4f5f6f7f8f9fafbfcfdfeff;
        s_tdata[255:128] = 128'h0;
        s_tkeep          = {16'h0000, 16'hFFFF};
        s_tlast  = 1'b0;
        s_tvalid = 1'b1;
        wait(s_tready);
        @(negedge clk);
        // beat1: payload only low 128b valid (6bc1..172a), high 128b invalid
        s_tdata[127:0]   = 128'h6bc1bee22e409f96e93d7e117393172a;
        s_tdata[255:128] = 128'h0;
        s_tkeep          = {16'h0000, 16'hFFFF};
        s_tlast  = 1'b1;
        s_tvalid = 1'b1;
        wait(s_tready);
        @(negedge clk);
        s_tvalid        = 1'b0;
        s_tlast         = 1'b0;

        // check output: low 128b should be 601ec313775789a5b7a7f504bbf3d228
        wait(m_tvalid);
        if (m_tdata[127:0] !== 128'h601ec313775789a5b7a7f504bbf3d228) begin
            $display("[FAIL] AES-256-CTR NIST block0 mismatch: got=%h", m_tdata[127:0]);
        end else begin
            $display("[PASS] AES-256-CTR NIST block0 matched.");
        end

        repeat(20) @(negedge clk);
        $finish;
    end

endmodule


