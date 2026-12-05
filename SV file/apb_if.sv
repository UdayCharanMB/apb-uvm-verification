interface apb_if(input logic PCLK);

    logic        PRESETn;
    logic        PSEL;
    logic        PENABLE;
    logic        PWRITE;

    logic [31:0] PADDR;
    logic [31:0] PWDATA;
    logic [31:0] PRDATA;

    logic        PREADY;
    logic        PSLVERR;

    // Driver clocking block
    clocking drv_cb @(negedge PCLK);
        output PSEL;
        output PENABLE;
        output PWRITE;
        output PADDR;
        output PWDATA;
    endclocking

    // Monitor clocking block
    clocking mon_cb @(posedge PCLK);
        input PRESETn;
        input PSEL;
        input PENABLE;
        input PWRITE;
        input PADDR;
        input PWDATA;
        input PRDATA;
        input PREADY;
        input PSLVERR;
    endclocking

endinterface
