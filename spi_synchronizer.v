`timescale 1ns / 1ps

module spi_synchronizer (
    input  wire i_clk,
    input  wire i_rst,
    input  wire i_async_in,
    output wire o_sync_out
);

    // XST attributes to prevent optimization and enforce placement
    (* ASYNC_REG = "TRUE" *) reg sync0;
    (* ASYNC_REG = "TRUE" *) reg sync1;
    (* ASYNC_REG = "TRUE" *) reg sync2;

    always @(posedge i_clk) begin
        if (i_rst) begin
            sync0 <= 1'b0;
            sync1 <= 1'b0;
            sync2 <= 1'b0;
        end else begin
            sync0 <= i_async_in;
            sync1 <= sync0;
            sync2 <= sync1;
        end
    end

    assign o_sync_out = sync2;

endmodule