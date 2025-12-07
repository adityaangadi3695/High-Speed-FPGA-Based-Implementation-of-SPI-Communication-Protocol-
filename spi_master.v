`timescale 1ns / 1ps

module spi_master #(
    parameter DATA_WIDTH = 8,
    parameter CLK_DIV    = 4,
    parameter DEBUG      = 0
)(
    input  wire                  i_clk,
    input  wire                  i_rst,
    input  wire                  i_start,
    input  wire [DATA_WIDTH-1:0] i_tx_data,
    input  wire                  i_cpol,
    input  wire                  i_cpha,
    input  wire                  i_miso,
    output reg                   o_sclk,
    output reg                   o_mosi,
    output reg                   o_cs_n,
    output reg  [DATA_WIDTH-1:0] o_rx_data,
    output reg                   o_busy,
    output reg                   o_done,
    output reg  [15:0]           o_edge_cnt
);

    // State Encoding
    localparam IDLE     = 2'b00;
    localparam TRANSFER = 2'b01;
    localparam FINISH   = 2'b10; // New State for CS Hold

    // Registers
    reg [1:0]  state;
    reg [15:0] clk_cnt;
    reg [4:0]  bit_cnt;
    reg [DATA_WIDTH-1:0] tx_shift;
    reg [DATA_WIDTH-1:0] rx_shift;
    
    // Latched Configuration
    reg       cpol_reg;
    reg       cpha_reg;

    // Synchronization
    wire      miso_sync;

    // Instantiate Synchronizer for MISO input
    spi_synchronizer u_miso_sync (
        .i_clk(i_clk), 
        .i_rst(i_rst), 
        .i_async_in(i_miso), 
        .o_sync_out(miso_sync)
    );

    always @(posedge i_clk) begin
        if (i_rst) begin
            state       <= IDLE;
            o_cs_n      <= 1'b1;
            o_sclk      <= 1'b0;
            o_mosi      <= 1'b0;
            o_busy      <= 1'b0;
            o_done      <= 1'b0;
            o_rx_data   <= {DATA_WIDTH{1'b0}};
            clk_cnt     <= 16'd0;
            bit_cnt     <= 5'd0;
            tx_shift    <= {DATA_WIDTH{1'b0}};
            rx_shift    <= {DATA_WIDTH{1'b0}};
            cpol_reg    <= 1'b0;
            cpha_reg    <= 1'b0;
            o_edge_cnt  <= 16'd0;
        end else begin
            // Default pulse reset
            o_done <= 1'b0;

            case (state)
                IDLE: begin
                    o_cs_n <= 1'b1;
                    o_busy <= 1'b0;
                    o_sclk <= i_cpol; // Idle state of SCLK is CPOL
                    
                    if (i_start) begin
                        state       <= TRANSFER;
                        o_busy      <= 1'b1;
                        o_cs_n      <= 1'b0;
                        
                        // Latch Mode and Data
                        cpol_reg    <= i_cpol;
                        cpha_reg    <= i_cpha;
                        tx_shift    <= i_tx_data;
                        rx_shift    <= {DATA_WIDTH{1'b0}};
                        
                        // Setup Counters
                        clk_cnt     <= 16'd0;
                        bit_cnt     <= 5'd0;
                        o_edge_cnt  <= 16'd0;

                        // CPHA=0: Data must be available BEFORE first SCLK edge
                        if (i_cpha == 1'b0) begin
                            o_mosi   <= i_tx_data[DATA_WIDTH-1];
                            tx_shift <= {i_tx_data[DATA_WIDTH-2:0], 1'b0};
                        end else begin
                            // CPHA=1: First edge is setup, data changes then
                            o_mosi   <= 1'b0; 
                        end
                    end
                end

                TRANSFER: begin
                    // Clock Divider
                    if (clk_cnt == (CLK_DIV - 1)) begin
                        clk_cnt <= 16'd0;
                        o_sclk  <= ~o_sclk; // Toggle SCLK
                        
                        // Edge Processing Logic
                        if (cpha_reg == 1'b0) begin 
                            // Mode 0/2: Sample Leading, Shift Trailing
                            if (bit_cnt[0] == 1'b0) begin 
                                rx_shift <= {rx_shift[DATA_WIDTH-2:0], miso_sync};
                            end else begin
                                if (bit_cnt < (DATA_WIDTH*2 - 1)) begin
                                    o_mosi   <= tx_shift[DATA_WIDTH-1];
                                    tx_shift <= {tx_shift[DATA_WIDTH-2:0], 1'b0};
                                end
                            end
                        end else begin 
                            // Mode 1/3: Shift Leading, Sample Trailing
                            if (bit_cnt[0] == 1'b0) begin
                                o_mosi   <= tx_shift[DATA_WIDTH-1];
                                tx_shift <= {tx_shift[DATA_WIDTH-2:0], 1'b0};
                            end else begin
                                rx_shift <= {rx_shift[DATA_WIDTH-2:0], miso_sync};
                            end
                        end

                        o_edge_cnt <= o_edge_cnt + 1'b1;
                        bit_cnt    <= bit_cnt + 1'b1;

                        // Check for Completion (16 edges)
                        if (bit_cnt == (DATA_WIDTH*2 - 1)) begin
                            // Instead of going IDLE immediately, go to FINISH
                            // This keeps CS_n LOW for one more half-period
                            state <= FINISH;
                            clk_cnt <= 16'd0;
                        end

                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end

                FINISH: begin
                    // Wait for one CLK_DIV period (Hold Time)
                    // Keep CS_n LOW, Keep SCLK stable
                    if (clk_cnt == (CLK_DIV - 1)) begin
                        state     <= IDLE;
                        o_busy    <= 1'b0;
                        o_done    <= 1'b1;
                        o_cs_n    <= 1'b1; // Now we raise CS
                        o_rx_data <= rx_shift;
                    end else begin
                        clk_cnt <= clk_cnt + 1'b1;
                    end
                end
            endcase
        end
    end

endmodule