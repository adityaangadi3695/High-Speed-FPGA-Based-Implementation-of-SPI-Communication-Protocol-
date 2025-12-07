`timescale 1ns / 1ps

module spi_slave #(
    parameter DATA_WIDTH = 8
)(
    input  wire                  i_clk,
    input  wire                  i_rst,
    input  wire                  i_cpol,
    input  wire                  i_cpha,
    input  wire                  i_sclk,
    input  wire                  i_cs_n,
    input  wire                  i_mosi,
    input  wire [DATA_WIDTH-1:0] i_tx_data,
    output reg                   o_miso,     
    output reg  [DATA_WIDTH-1:0] o_rx_data,
    output reg                   o_rx_valid,
    output reg                   o_err
);

    // Synchronized Inputs
    wire sclk_sync, cs_n_sync, mosi_sync;
    
    // Edge Detection Registers
    reg sclk_old;
    reg cs_n_old;

    // Data Path Registers
    reg [DATA_WIDTH-1:0] tx_shift;
    reg [DATA_WIDTH-1:0] rx_shift;
    reg [4:0]            bit_cnt;
    
    // Latch setup on CS_n fall
    reg cpol_lat, cpha_lat;

    // Instantiate Synchronizers
    spi_synchronizer u_sync_sclk (.i_clk(i_clk), .i_rst(i_rst), .i_async_in(i_sclk), .o_sync_out(sclk_sync));
    spi_synchronizer u_sync_cs   (.i_clk(i_clk), .i_rst(i_rst), .i_async_in(i_cs_n), .o_sync_out(cs_n_sync));
    spi_synchronizer u_sync_mosi (.i_clk(i_clk), .i_rst(i_rst), .i_async_in(i_mosi), .o_sync_out(mosi_sync));

    // Basic Edge Detect Logic
    wire sclk_rise = (sclk_sync && !sclk_old);
    wire sclk_fall = (!sclk_sync && sclk_old);
    wire cs_fall   = (!cs_n_sync && cs_n_old);
    wire cs_rise   = (cs_n_sync && !cs_n_old);

    // ------------------------------------------------------------------------
    // Combinatorial Edge Selection Logic (The Fix)
    // Determines if the current edge is a "Sample" or "Shift" based on Mode.
    // ------------------------------------------------------------------------
    wire w_sample_edge;
    wire w_shift_edge;

    // Logic:
    // CPHA=0, CPOL=0 -> Sample Rise, Shift Fall
    // CPHA=0, CPOL=1 -> Sample Fall, Shift Rise
    // CPHA=1, CPOL=0 -> Shift Rise, Sample Fall
    // CPHA=1, CPOL=1 -> Shift Fall, Sample Rise
    
    assign w_sample_edge = (cpha_lat) ? 
                           (cpol_lat ? sclk_rise : sclk_fall) : 
                           (cpol_lat ? sclk_fall : sclk_rise);
                           
    assign w_shift_edge  = (cpha_lat) ? 
                           (cpol_lat ? sclk_fall : sclk_rise) : 
                           (cpol_lat ? sclk_rise : sclk_fall);

    // ------------------------------------------------------------------------
    // Main Sequential Block
    // ------------------------------------------------------------------------
    always @(posedge i_clk) begin
        if (i_rst) begin
            sclk_old   <= 1'b0;
            cs_n_old   <= 1'b1;
            tx_shift   <= {DATA_WIDTH{1'b0}};
            rx_shift   <= {DATA_WIDTH{1'b0}};
            bit_cnt    <= 5'd0;
            o_miso     <= 1'b0;
            o_rx_data  <= {DATA_WIDTH{1'b0}};
            o_rx_valid <= 1'b0;
            o_err      <= 1'b0;
            cpol_lat   <= 1'b0;
            cpha_lat   <= 1'b0;
        end else begin
            sclk_old <= sclk_sync;
            cs_n_old <= cs_n_sync;
            o_rx_valid <= 1'b0; // Pulse default
            o_err      <= 1'b0; // Pulse default

            // --- CS_n Control ---
            if (cs_fall) begin
                // Reset transaction
                bit_cnt    <= 5'd0;
                cpol_lat   <= i_cpol;
                cpha_lat   <= i_cpha;
                rx_shift   <= {DATA_WIDTH{1'b0}};
                
                // Preload TX Data
                tx_shift   <= i_tx_data;
                
                // CPHA=0: Output MSB immediately on CS fall
                if (i_cpha == 1'b0) begin
                    o_miso   <= i_tx_data[DATA_WIDTH-1];
                    tx_shift <= {i_tx_data[DATA_WIDTH-2:0], 1'b0};
                end else begin
                    // CPHA=1: Output MSB on first SCLK edge
                    o_miso   <= i_tx_data[DATA_WIDTH-1]; 
                end
            end

            else if (!cs_n_sync) begin
                // --- Active Transaction ---
                
                // Use the wire logic we defined above
                if (w_sample_edge) begin
                    rx_shift <= {rx_shift[DATA_WIDTH-2:0], mosi_sync};
                    bit_cnt  <= bit_cnt + 1'b1;
                end

                if (w_shift_edge) begin
                    o_miso   <= tx_shift[DATA_WIDTH-1];
                    tx_shift <= {tx_shift[DATA_WIDTH-2:0], 1'b0};
                end
            end

            else if (cs_rise) begin
                // End of transaction
                if (bit_cnt == DATA_WIDTH) begin
                    o_rx_data  <= rx_shift;
                    o_rx_valid <= 1'b1;
                end else if (bit_cnt != 0) begin
                    o_err <= 1'b1; // Incomplete byte
                end
            end
        end
    end

endmodule