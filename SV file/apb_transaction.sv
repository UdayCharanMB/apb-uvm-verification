class apb_transaction;

    rand bit        write;
    rand bit [31:0] addr;
    rand bit [31:0] data;

    constraint addr_c {
        addr inside {[32'h0000_0000:
                      32'h0000_003C]};
        addr[1:0] == 2'b00;
    }

    constraint write_c {
        write dist {1 := 50, 0 := 50};
    }

    function void display();

        $display(
            "WRITE=%0b ADDR=%0h DATA=%0h",
            write, addr, data
        );

    endfunction

endclass
