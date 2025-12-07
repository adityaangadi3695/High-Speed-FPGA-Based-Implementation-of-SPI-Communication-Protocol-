`timescale 1ns / 1ps

module spi_loopback_top #(
    parameter DATA_WIDTH = 8,
    parameter CLK_DIV    = 4,
    parameter DEBUG      = 0
)(
    input  wire                  i_clk,
    input  wire                  i_rst,
    input  wire                  i_start,
    input  wire [DATA_WIDTH-1:0] i_master_tx,
    input  wire [DATA_WIDTH-1:0] i_slave_tx,
    input  wire                  i_cpol,
    input  wire                  i_cpha,
    output wire [DATA_WIDTH-1:0] o_master_rx,
    output wire                  o_master_done,
    output wire [DATA_WIDTH-1:0] o_slave_rx,
    output wire                  o_slave_valid,
    output wire                  o_slave_err,
    output wire                  o_sclk,
    output wire                  o_cs_n,
    output wire                  o_mosi,
    inout  wire                  io_miso
);

    wire slave_miso_data;

    // SPI Master Instance
    spi_master #(
        .DATA_WIDTH(DATA_WIDTH),
        .CLK_DIV(CLK_DIV),
        .DEBUG(DEBUG)
    ) u_master (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_start(i_start),
        .i_tx_data(i_master_tx),
        .i_cpol(i_cpol),
        .i_cpha(i_cpha),
        .i_miso(io_miso),
        .o_sclk(o_sclk),
        .o_mosi(o_mosi),
        .o_cs_n(o_cs_n),
        .o_rx_data(o_master_rx),
        .o_busy(),
        .o_done(o_master_done),
        .o_edge_cnt()
    );

    // SPI Slave Instance
    spi_slave #(
        .DATA_WIDTH(DATA_WIDTH)
    ) u_slave (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_cpol(i_cpol),
        .i_cpha(i_cpha),
        .i_sclk(o_sclk),
        .i_cs_n(o_cs_n),
        .i_mosi(o_mosi),
        .i_tx_data(i_slave_tx),
        .o_miso(slave_miso_data), // Connects to internal wire, not tri-state
        .o_rx_data(o_slave_rx),
        .o_rx_valid(o_slave_valid),
        .o_err(o_slave_err)
    );

    // Tri-state MISO Logic (The "Answers" Implementation)
    // When CS_n is LOW (Active 0), drive Slave Data. Otherwise High-Z.
    assign io_miso = (o_cs_n == 1'b0) ? slave_miso_data : 1'bz;

endmodule