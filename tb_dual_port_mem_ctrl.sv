`timescale 1ns/1ps
module tb_dual_port_mem_ctrl #(
    parameter integer ADDR_WIDTH = 4,
    parameter integer DATA_WIDTH = 16,
    parameter integer RANDOM_CYCLES = 1500
);
    localparam integer DEPTH = 2**ADDR_WIDTH;
    reg clk = 0;
    always #5 clk = ~clk;

    reg rst = 1;
    reg a_valid = 0, a_write = 0, b_valid = 0, b_write = 0;
    reg [ADDR_WIDTH-1:0] a_addr = 0, b_addr = 0;
    reg [DATA_WIDTH-1:0] a_wdata = 0, b_wdata = 0;
    wire a_ready, b_ready, a_rvalid, b_rvalid, b_conflict;
    wire [DATA_WIDTH-1:0] a_rdata, b_rdata;

    dual_port_mem_ctrl #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) dut (
        .clk(clk), .rst(rst),
        .a_valid(a_valid), .a_write(a_write), .a_addr(a_addr), .a_wdata(a_wdata),
        .a_ready(a_ready), .a_rvalid(a_rvalid), .a_rdata(a_rdata),
        .b_valid(b_valid), .b_write(b_write), .b_addr(b_addr), .b_wdata(b_wdata),
        .b_ready(b_ready), .b_rvalid(b_rvalid), .b_rdata(b_rdata),
        .b_conflict(b_conflict)
    );

    reg [DATA_WIDTH-1:0] model [0:DEPTH-1];
    reg [DEPTH-1:0] initialized = 0;
    integer cycles = 0;
    integer accepts_a = 0, accepts_b = 0, reads_a = 0, reads_b = 0;
    integer blocks_b = 0, same_rr = 0, same_ww = 0, same_ar_bw = 0, same_aw_br = 0;
    integer both_distinct = 0, reset_cycles = 0;
    reg [DATA_WIDTH-1:0] expect_hold_a = 0, expect_hold_b = 0;
    reg [31:0] rng = 32'hC0FFEE05;
    reg [31:0] rnd;
    reg random_av, random_aw, random_bv, random_bw;
    reg [ADDR_WIDTH-1:0] random_aa, random_ba;
    reg [DATA_WIDTH-1:0] random_ad, random_bd;
    reg pending_b;
    reg prev_b_blocked = 0;
    reg prev_b_write = 0;
    reg [ADDR_WIDTH-1:0] prev_b_addr = 0;
    reg [DATA_WIDTH-1:0] prev_b_wdata = 0;
    integer i;

    // Portable deterministic pseudo-random sequence: xorshift32.
    function [31:0] rand32;
        begin
            rng = rng ^ (rng << 13);
            rng = rng ^ (rng >> 17);
            rng = rng ^ (rng << 5);
            rand32 = rng;
        end
    endfunction

    // One scoreboard-driven clock cycle. Model lives independently of DUT.
    task step;
        input r;
        input av, aw;
        input [ADDR_WIDTH-1:0] aa;
        input [DATA_WIDTH-1:0] ad;
        input bv, bw;
        input [ADDR_WIDTH-1:0] ba;
        input [DATA_WIDTH-1:0] bd;
        reg col, ea, eb, era, erb;
        begin
            @(negedge clk);
            if (!r && prev_b_blocked &&
                (!bv || bw !== prev_b_write || ba !== prev_b_addr ||
                 (bw && bd !== prev_b_wdata)))
                $fatal(1,"Stimulus dropped or changed a stalled B request");
            rst = r;
            a_valid = av; a_write = aw; a_addr = aa; a_wdata = ad;
            b_valid = bv; b_write = bw; b_addr = ba; b_wdata = bd;
            #1;

            // Independent protocol decision using a case split.
            col = 0;
            ea = 0;
            eb = 0;
            if (!r) begin
                ea = av;
                eb = bv;
                if (av && bv && aa == ba) begin
                    case ({aw, bw})
                        2'b00: begin same_rr = same_rr + 1; end
                        2'b01: begin same_ar_bw = same_ar_bw + 1; col = 1; end
                        2'b10: begin same_aw_br = same_aw_br + 1; col = 1; end
                        2'b11: begin same_ww = same_ww + 1; col = 1; end
                    endcase
                    if (col) eb = 0;
                end
            end

            if (a_ready !== !r || b_ready !== (!r && !col) ||
                b_conflict !== col)
                $fatal(1, "Handshake mismatch cycle %0d A[%0d] B[%0d]", cycles, aa, ba);

            era = ea && !aw;
            erb = eb && !bw;

            if (r) begin
                expect_hold_a = 0;
                expect_hold_b = 0;
                reset_cycles = reset_cycles + 1;
            end else begin
                // Gather expectations before writes. Random reads occur only
                // after a full directed initialization pass; fail on undefined.
                if (era) begin
                    if (!initialized[aa]) $fatal(1,"Test read unknown A address");
                    expect_hold_a = model[aa];
                end
                if (erb) begin
                    if (!initialized[ba]) $fatal(1,"Test read unknown B address");
                    expect_hold_b = model[ba];
                end
                if (ea && aw) begin
                    model[aa] = ad;
                    initialized[aa] = 1;
                end
                if (eb && bw) begin
                    model[ba] = bd;
                    initialized[ba] = 1;
                end
            end
            @(posedge clk); #1;
            if (a_rvalid !== era || b_rvalid !== erb)
                $fatal(1,"Read-valid mismatch cycle %0d",cycles);
            // Check both data outputs every cycle, including held values.
            if (a_rdata !== expect_hold_a || b_rdata !== expect_hold_b)
                $fatal(1,"Data mismatch cycle %0d A=%h exp=%h B=%h exp=%h",
                       cycles,a_rdata,expect_hold_a,b_rdata,expect_hold_b);
            cycles = cycles + 1;
            accepts_a = accepts_a + ea;
            accepts_b = accepts_b + eb;
            reads_a = reads_a + era;
            reads_b = reads_b + erb;
            blocks_b = blocks_b + col;
            prev_b_blocked = col;
            prev_b_write = bw;
            prev_b_addr = ba;
            prev_b_wdata = bd;
            if (ea && eb && aa != ba) both_distinct = both_distinct + 1;
        end
    endtask

    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("waveform.vcd");
            $dumpvars(0, tb_dual_port_mem_ctrl);
        end
        $display("CONFIG ADDR_WIDTH=%0d DATA_WIDTH=%0d RANDOM_CYCLES=%0d SEED=C0FFEE05",
                 ADDR_WIDTH,DATA_WIDTH,RANDOM_CYCLES);
        step(1,1,1,0,0,1,1,0,0); // Reset blocks both ports.
        for (i=0; i<DEPTH; i=i+1)
            step(0,1,1,i,(i*7+3),0,0,0,0);
        // Boundary addresses, independent simultaneous write/write.
        step(0,1,1,0,'h55,1,1,DEPTH-1,'hAA);
        step(0,1,0,0,0,1,0,DEPTH-1,0);
        // Same address RR; conflicting writes (B stalls).
        step(0,1,0,0,0,1,0,0,0);
        step(0,1,1,0,'h11,1,1,0,'h22);
        step(0,1,0,0,0,1,1,0,'h22); // B holds request; observe A write.
        step(0,0,0,0,0,1,1,0,'h22); // B retry.
        step(0,1,0,0,0,1,0,0,0); // Observe B retry write.
        // A read versus B write; B must not mutate memory until accepted.
        step(0,1,0,0,0,1,1,0,'h33);
        step(0,1,0,0,0,1,1,0,'h33); // Still stalled; no B mutation.
        step(0,0,0,0,0,1,1,0,'h33);
        // A write versus B read; B must receive new data after retry.
        step(0,1,1,0,'h44,1,0,0,0);
        step(0,0,0,0,0,1,0,0,0);
        // Reset must not erase memory.
        step(1,1,1,0,'h99,1,0,0,0);
        step(0,1,0,0,0,1,0,DEPTH-1,0);
        step(0,0,0,0,0,0,0,0,0);

        // Random A requests; random B requests retained across stalls.
        // A forced same-address pattern increases collision coverage.
        random_bv = 0; random_bw = 0; random_ba = 0; random_bd = 0;
        pending_b = 0;
        for (i=0; i<RANDOM_CYCLES; i=i+1) begin
            rnd = rand32(); random_av = rnd[0]; random_aw = rnd[1];
            random_aa = rand32(); random_ad = rand32();
            if (!pending_b) begin
                rnd = rand32(); random_bv = rnd[0]; random_bw = rnd[1];
                if (rnd[2]) random_ba = random_aa; else random_ba = rand32();
                random_bd = rand32();
            end
            step(0,random_av,random_aw,random_aa,random_ad,
                   random_bv,random_bw,random_ba,random_bd);
            pending_b = b_conflict && random_bv;
        end
        if (pending_b)
            step(0,0,0,0,0,random_bv,random_bw,random_ba,random_bd);

        // End-to-end memory audit on both ports.
        for (i=0; i<DEPTH; i=i+1)
            step(0,1,0,i,0,1,0,i,0);

        if (!(same_rr && same_ww && same_ar_bw && same_aw_br &&
              both_distinct && blocks_b && reads_a && reads_b && reset_cycles==2))
            $fatal(1,"Required functional coverpoints not reached");
        $display("COVER cycles=%0d a_accept=%0d b_accept=%0d a_reads=%0d b_reads=%0d b_stalls=%0d",
                 cycles,accepts_a,accepts_b,reads_a,reads_b,blocks_b);
        $display("COVER same_RR=%0d same_WW=%0d same_AR_BW=%0d same_AW_BR=%0d distinct_both=%0d reset=%0d",
                 same_rr,same_ww,same_ar_bw,same_aw_br,both_distinct,reset_cycles);
        $display("PASS: all handshake, read data, collision and reset checks; full memory audit.");
        $finish;
    end
endmodule
