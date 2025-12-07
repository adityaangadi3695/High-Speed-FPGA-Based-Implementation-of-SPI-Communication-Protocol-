`timescale 1ns / 1ps

module tb_gauntlet;

    parameter DATA_WIDTH = 8;
    parameter CLK_PERIOD = 20; // 50MHz Clock
    
    // KEEPING SAFE PARAMETERS FROM PREVIOUS SUCCESSFUL RUN
    // Round trip synchronizer delay is ~7 cycles. 
    // DIV 32 = Half period of 16 cycles. This is extremely safe.
    parameter CLK_DIV_DEFAULT = 32; 

    reg                   i_clk;
    reg                   i_rst;
    reg                   i_start;
    reg  [DATA_WIDTH-1:0] i_master_tx;
    reg  [DATA_WIDTH-1:0] i_slave_tx;
    reg                   i_cpol;
    reg                   i_cpha;

    // Outputs
    wire [DATA_WIDTH-1:0] o_master_rx;
    wire                  o_master_done;
    wire [DATA_WIDTH-1:0] o_slave_rx;
    wire                  o_slave_valid;
    wire                  o_slave_err;
    wire                  o_sclk;
    wire                  o_cs_n;
    wire                  o_mosi;
    wire                  io_miso;

    // Stats
    integer pass_cnt;
    integer fail_cnt;
    integer i;
    
    // DUT Instantiation
    spi_loopback_top #(
        .DATA_WIDTH(DATA_WIDTH), 
        .CLK_DIV(CLK_DIV_DEFAULT), 
        .DEBUG(1)
    ) dut (
        .i_clk(i_clk), 
        .i_rst(i_rst), 
        .i_start(i_start),
        .i_master_tx(i_master_tx), 
        .i_slave_tx(i_slave_tx),
        .i_cpol(i_cpol), 
        .i_cpha(i_cpha),
        .o_master_rx(o_master_rx), 
        .o_master_done(o_master_done),
        .o_slave_rx(o_slave_rx), 
        .o_slave_valid(o_slave_valid),
        .o_slave_err(o_slave_err),
        .o_sclk(o_sclk), 
        .o_cs_n(o_cs_n), 
        .o_mosi(o_mosi),
        .io_miso(io_miso)
    );

    // Clock Generation
    always #(CLK_PERIOD/2) i_clk = ~i_clk;

    // Pullup on MISO
    assign (weak1, weak0) io_miso = 1'b1;

    // Task: Jitter
    task jitter_miso;
        begin
            if (!o_cs_n) begin
                force io_miso = ~io_miso;
                #2; 
                release io_miso;
            end
        end
    endtask

    // Task: Run Test with Cosmetic Output
    task run_test;
        input [DATA_WIDTH-1:0] m_data;
        input [DATA_WIDTH-1:0] s_data;
        input cpol_in;
        input cpha_in;
        
        integer mode_num;
        
        begin
            i_master_tx = m_data;
            i_slave_tx  = s_data;
            i_cpol      = cpol_in;
            i_cpha      = cpha_in;
            
            // Calculate Mode for display
            mode_num = {cpol_in, cpha_in};

            // -----------------------------------------------------------
            // COSMETIC: Pre-Test Info
            // -----------------------------------------------------------
            $display("----------------------------------------------------------------");
            $display(" TEST START: SPI Mode %0d (CPOL=%b, CPHA=%b)", mode_num, cpol_in, cpha_in);
            $display("   -> Inputs: Master TX = 0x%h | Slave TX = 0x%h", m_data, s_data);
            
            // Wait for Idle
            wait(o_master_done == 0 && o_busy_check == 0);
            @(posedge i_clk);
            
            i_start = 1;
            @(posedge i_clk);
            i_start = 0;

            // Wait for Master Done
            wait(o_master_done == 1);
            
            // KEEPING THE CRITICAL FIX: Wait for Slave to catch up!
            repeat(20) @(posedge i_clk);
            
            // Verify
            if (o_master_rx !== s_data || o_slave_rx !== m_data) begin
                $display("   -> RESULT: [FAIL] Mismatch Detected!");
                $display("      EXP Master RX: 0x%h | GOT: 0x%h", s_data, o_master_rx);
                $display("      EXP Slave  RX: 0x%h | GOT: 0x%h", m_data, o_slave_rx);
                fail_cnt = fail_cnt + 1;
            end else begin
                $display("   -> RESULT: [PASS] Data verified successfully.");
                $display("      Master RX: 0x%h | Slave RX: 0x%h", o_master_rx, o_slave_rx);
                pass_cnt = pass_cnt + 1;
            end
            
            @(posedge i_clk);
            @(posedge i_clk);
        end
    endtask
    
    wire o_busy_check = dut.u_master.o_busy;

    initial begin
        // Initialize
        i_clk = 0;
        i_rst = 1;
        i_start = 0;
        i_master_tx = 0;
        i_slave_tx = 0;
        i_cpol = 0;
        i_cpha = 0;
        pass_cnt = 0;
        fail_cnt = 0;

        // Reset Pulse
        #(CLK_PERIOD * 5);
        i_rst = 0;
        #(CLK_PERIOD * 5);

        // -----------------------------------------------------------
        // COSMETIC: Header
        // -----------------------------------------------------------
        $display("\n\n");
        $display("================================================================");
        $display("  HIGH SPEED FPGA SPI PROTOCOL - SYSTEM VERIFICATION");
        $display("================================================================");
        $display("  Config: CLK_DIV = %0d | Wait States = 20 cycles", CLK_DIV_DEFAULT);
        $display("  Status: Starting Directed and Random Tests...");
        $display("================================================================");

        // Directed Tests
        run_test(8'hA5, 8'h5A, 0, 0); // Mode 0
        run_test(8'hFF, 8'h00, 0, 1); // Mode 1
        run_test(8'h12, 8'h34, 1, 0); // Mode 2
        run_test(8'hCA, 8'hFE, 1, 1); // Mode 3

        // Random Tests
        $display("\n----------------------------------------------------------------");
        $display("  STARTING RANDOM STRESS TESTS");
        $display("----------------------------------------------------------------");
        for (i=0; i<10; i=i+1) begin
             run_test($random, $random, $random%2, $random%2);
        end

        // -----------------------------------------------------------
        // COSMETIC: Final Summary
        // -----------------------------------------------------------
        $display("\n================================================================");
        $display("  FINAL SIMULATION REPORT");
        $display("================================================================");
        $display("  TOTAL TESTS RUN : %0d", pass_cnt + fail_cnt);
        $display("  PASSED          : %0d", pass_cnt);
        $display("  FAILED          : %0d", fail_cnt);
        $display("================================================================");
        
        if (fail_cnt == 0) begin
            $display("\n  *** SUCCESS: ALL TESTS PASSED. SYSTEM READY FOR FPGA. ***\n");
        end else begin
            $display("\n  !!! FAILURE: ERRORS DETECTED. CHECK LOGS ABOVE. !!!\n");
        end
        
        $finish;
    end

endmodule