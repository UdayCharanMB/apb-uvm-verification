module apb_slave (
    input  logic        PCLK,
    input  logic        PRESETn,

    input  logic        PSEL,
    input  logic        PENABLE,
    input  logic        PWRITE,
    input  logic [31:0] PADDR,
    input  logic [31:0] PWDATA,

    output logic        PREADY,
    output logic        PSLVERR,
    output logic [31:0] PRDATA
);

    logic [31:0] reg_mem [0:15];
    logic [1:0]  wait_count;

    logic [3:0] addr_index;
    logic       addr_valid;
    logic       access_phase;

    assign addr_index = PADDR[5:2];

    assign addr_valid =
        (PADDR[7:6] == 2'b00) &&
        (PADDR[1:0] == 2'b00);

    assign access_phase = PSEL && PENABLE;

    // APB ready signal
    assign PREADY = (wait_count == 0);

    // Error response for invalid addresses
    assign PSLVERR = access_phase && PREADY && !addr_valid;

    // Read data
    always_comb begin
        if (addr_valid)
            PRDATA = reg_mem[addr_index];
        else
            PRDATA = 32'h0000_0000;
    end

    // Register storage and wait-state generation
    always_ff @(posedge PCLK or negedge PRESETn) begin

        if (!PRESETn) begin
            wait_count <= 0;

            for (int i = 0; i < 16; i++)
                reg_mem[i] <= 0;

        end else begin

            // Setup phase: load wait-state count
            if (PSEL && !PENABLE) begin
                wait_count <= PADDR[3:2];
            end

            // Access phase: count down wait states
            else if (access_phase && !PREADY) begin
                wait_count <= wait_count - 1'b1;
            end

            // Complete transfer
            else if (access_phase && PREADY) begin

                if (PWRITE && addr_valid)
                    reg_mem[addr_index] <= PWDATA;

                wait_count <= 0;
            end
        end
    end

endmodule
