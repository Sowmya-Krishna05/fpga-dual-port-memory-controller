`timescale 1ns/1ps
// Original learning design: synchronous dual-port memory controller.
// Addresses are word indexes. Capacity = 2**ADDR_WIDTH words.
// A request is accepted only on an edge at which valid && ready.
// Collision policy: simultaneous requests to the same address are allowed
// only if both are reads. Otherwise, A is accepted and B must retry.
module dual_port_mem_ctrl #(
    parameter integer ADDR_WIDTH = 4,
    parameter integer DATA_WIDTH = 16
)(
    input  wire                   clk,
    input  wire                   rst,
    input  wire                   a_valid,
    input  wire                   a_write,
    input  wire [ADDR_WIDTH-1:0]  a_addr,
    input  wire [DATA_WIDTH-1:0]  a_wdata,
    output wire                   a_ready,
    output reg                    a_rvalid,
    output reg  [DATA_WIDTH-1:0]  a_rdata,
    input  wire                   b_valid,
    input  wire                   b_write,
    input  wire [ADDR_WIDTH-1:0]  b_addr,
    input  wire [DATA_WIDTH-1:0]  b_wdata,
    output wire                   b_ready,
    output reg                    b_rvalid,
    output reg  [DATA_WIDTH-1:0]  b_rdata,
    output wire                   b_conflict
);
    localparam integer DEPTH = 2**ADDR_WIDTH;
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Read/read is safe. Serialize any same-address access involving a write.
    assign b_conflict = !rst && a_valid && b_valid &&
                        (a_addr == b_addr) && (a_write || b_write);
    assign a_ready = !rst;
    assign b_ready = !rst && !b_conflict;

    wire a_accept = a_valid && a_ready;
    wire b_accept = b_valid && b_ready;

    always @(posedge clk) begin
        if (rst) begin
            a_rvalid <= 1'b0;
            b_rvalid <= 1'b0;
            a_rdata  <= {DATA_WIDTH{1'b0}};
            b_rdata  <= {DATA_WIDTH{1'b0}};
            // No reset loop over mem: memory contents persist.
        end else begin
            a_rvalid <= a_accept && !a_write;
            b_rvalid <= b_accept && !b_write;

            if (a_accept) begin
                if (a_write)
                    mem[a_addr] <= a_wdata;
                else
                    a_rdata <= mem[a_addr];
            end

            if (b_accept) begin
                if (b_write)
                    mem[b_addr] <= b_wdata;
                else
                    b_rdata <= mem[b_addr];
            end
        end
    end
endmodule
