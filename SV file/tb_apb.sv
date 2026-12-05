`timescale 1ns/1ps

module tb_apb;

    logic PCLK;

    // Clock generation: 10ns period
    initial begin
        PCLK = 0;
        forever #5 PCLK = ~PCLK;
    end

    apb_if intf(PCLK);

    // DUT
    apb_slave DUT (
        .PCLK    (PCLK),
        .PRESETn (intf.PRESETn),
        .PSEL    (intf.PSEL),
        .PENABLE (intf.PENABLE),
        .PWRITE  (intf.PWRITE),
        .PADDR   (intf.PADDR),
        .PWDATA  (intf.PWDATA),
        .PREADY  (intf.PREADY),
        .PSLVERR (intf.PSLVERR),
        .PRDATA  (intf.PRDATA)
    );

    // Reference model
    logic [31:0] ref_mem [0:15];

    int error_count = 0;
    int transaction_count = 0;

    // Coverage variables
    bit cov_write;
    bit [3:0] cov_addr;
    int cov_wait;

    covergroup apb_cg;

        cp_write: coverpoint cov_write {
            bins read  = {0};
            bins write = {1};
        }

        cp_addr: coverpoint cov_addr {
            bins low_regs  = {[0:3]};
            bins mid_regs  = {[4:11]};
            bins high_regs = {[12:15]};
        }

        cp_wait: coverpoint cov_wait {
            bins zero_wait = {0};
            bins one_wait  = {1};
            bins two_wait  = {2};
            bins three_wait = {3};
        }

        write_addr_cross:
            cross cp_write, cp_addr;

    endgroup

    apb_cg coverage = new();

    // Reset
    task automatic reset_dut();

        intf.PRESETn = 0;
        intf.PSEL    = 0;
        intf.PENABLE = 0;
        intf.PWRITE  = 0;
        intf.PADDR   = 0;
        intf.PWDATA  = 0;

        repeat (3) @(negedge PCLK);

        intf.PRESETn = 1;

        $display("[%0t] RESET RELEASED", $time);

    endtask

    // APB driver task
    task automatic apb_transfer(
        input bit        write,
        input logic [31:0] addr,
        input logic [31:0] data
    );

        // SETUP phase
        @(negedge PCLK);

        intf.PSEL    = 1;
        intf.PENABLE = 0;
        intf.PWRITE  = write;
        intf.PADDR   = addr;
        intf.PWDATA  = data;

        // ACCESS phase
        @(negedge PCLK);

        intf.PENABLE = 1;

        // Wait for PREADY
        while (intf.PREADY !== 1'b1)
            @(negedge PCLK);

        // End transfer
        @(negedge PCLK);

        intf.PSEL    = 0;
        intf.PENABLE = 0;
        intf.PWRITE  = 0;
        intf.PADDR   = 0;
        intf.PWDATA  = 0;

    endtask

    // Passive monitor and scoreboard
    initial begin

        int observed_waits;

        observed_waits = 0;

        forever begin

            @(posedge PCLK);

            if (!intf.PRESETn) begin

                for (int i = 0; i < 16; i++)
                    ref_mem[i] = 0;

                observed_waits = 0;

            end

            else if (intf.PSEL && intf.PENABLE) begin

                if (!intf.PREADY) begin

                    observed_waits++;

                end

                else begin

                    transaction_count++;

                    cov_write = intf.PWRITE;
                    cov_addr  = intf.PADDR[5:2];
                    cov_wait  = observed_waits;

                    coverage.sample();

                    observed_waits = 0;

                    // Invalid address check
                    if ((intf.PADDR[7:6] != 2'b00) ||
                        (intf.PADDR[1:0] != 2'b00)) begin

                        if (intf.PSLVERR !== 1'b1) begin

                            error_count++;

                            $error("INVALID ADDRESS ERROR MISSING");

                        end

                        else begin

                            $display(
                                "[PASS] Invalid address error: %h",
                                intf.PADDR
                            );

                        end

                    end

                    // Valid write
                    else if (intf.PWRITE) begin

                        ref_mem[intf.PADDR[5:2]]
                            = intf.PWDATA;

                        $display(
                            "[WRITE] ADDR=%h DATA=%h",
                            intf.PADDR,
                            intf.PWDATA
                        );

                    end

                    // Valid read
                    else begin

                        if (intf.PRDATA !==
                            ref_mem[intf.PADDR[5:2]]) begin

                            error_count++;

                            $error(
                                "[FAIL] ADDR=%h EXP=%h ACT=%h",
                                intf.PADDR,
                                ref_mem[intf.PADDR[5:2]],
                                intf.PRDATA
                            );

                        end

                        else begin

                            $display(
                                "[PASS] READ ADDR=%h DATA=%h",
                                intf.PADDR,
                                intf.PRDATA
                            );

                        end

                    end

                end

            end

            else begin

                observed_waits = 0;

            end

        end

    end

    // APB protocol assertions

    // Setup must transition to access
    property setup_to_access;

        @(posedge PCLK)
        disable iff (!intf.PRESETn)

        intf.PSEL && !intf.PENABLE
        |=> intf.PSEL && intf.PENABLE;

    endproperty

    assert property (setup_to_access)
        else $error("APB SETUP TO ACCESS VIOLATION");


    // PENABLE must not be high when PSEL is low
    property penable_requires_psel;

        @(posedge PCLK)
        disable iff (!intf.PRESETn)

        intf.PENABLE |-> intf.PSEL;

    endproperty

    assert property (penable_requires_psel)
        else $error("PENABLE WITHOUT PSEL");


    // Control signals stable during wait states
    property stable_during_wait;

        @(posedge PCLK)
        disable iff (!intf.PRESETn)

        intf.PSEL && intf.PENABLE && !intf.PREADY
        |=> intf.PSEL &&
            intf.PENABLE &&
            $stable(intf.PADDR) &&
            $stable(intf.PWRITE) &&
            $stable(intf.PWDATA);

    endproperty

    assert property (stable_during_wait)
        else $error("APB CONTROL SIGNAL CHANGED DURING WAIT");


    // Test sequence
    initial begin

        apb_transaction tr;

        reset_dut();

        $display("\n===== DIRECTED TESTS =====");

        // Zero wait write/read
        apb_transfer(1, 32'h00, 32'h1234_ABCD);
        apb_transfer(0, 32'h00, 32'h0000_0000);

        // One wait write/read
        apb_transfer(1, 32'h04, 32'hDEAD_BEEF);
        apb_transfer(0, 32'h04, 32'h0000_0000);

        // Two wait states
        apb_transfer(1, 32'h08, 32'h5555_AAAA);
        apb_transfer(0, 32'h08, 32'h0000_0000);

        // Three wait states
        apb_transfer(1, 32'h0C, 32'hFACE_CAFE);
        apb_transfer(0, 32'h0C, 32'h0000_0000);

        // Invalid address
        apb_transfer(0, 32'h40, 32'h0000_0000);

        $display("\n===== RANDOMIZED TESTS =====");

        tr = new();

        repeat (100) begin

            if (!tr.randomize())
                $fatal("RANDOMIZATION FAILED");

            tr.display();

            apb_transfer(
                tr.write,
                tr.addr,
                tr.data
            );

        end

        repeat (3) @(negedge PCLK);

        $display("\n===== FINAL REPORT =====");

        $display("Transactions = %0d",
                 transaction_count);

        $display("Errors = %0d",
                 error_count);

        $display("Functional Coverage = %0.2f%%",
                 coverage.get_coverage());

        if (error_count == 0)
            $display("TEST PASSED");
        else
            $display("TEST FAILED");

        $finish;

    end

endmodule
