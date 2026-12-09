`timescale 1ps / 1ps
module tb_rtl_init();

	 logic clk;
    logic rst_n;
    logic en;
    logic rdy;
    logic [7:0] addr;
    logic [7:0] wrdata;
    logic wren;

    // instantiate dut
    init dut (
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .rdy(rdy),
        .addr(addr),
        .wrdata(wrdata),
        .wren(wren)
    );

    // 50MHz clock (20ns period = 20000ps, switch every 10000ps)
    initial begin
        clk = 0;
        forever #10000 clk = ~clk;
    end

    
    initial begin
		  int errors = 0;
		  
        // initial values
        rst_n = 0;
        en = 0;
                
        repeat(2) @(posedge clk);
        rst_n = 1; // release reset 

        // wait for rdy
        wait (rdy === 1'b1);
        @(negedge clk); 

        // en for 1 cycle
        en = 1;
		  
		  for (int i = 0; i < 256; i++) begin
            @(negedge clk);
            if (i == 0) en = 1'b0; // deassert en after 1 posedge

            if (rdy !== 1'b0 || wren !== 1'b1 || addr !== i[7:0] || wrdata !== i[7:0]) begin
                $error("Init mismatch at i=%0d: rdy=%b, wren=%b, addr=%0d, wrdata=%0d",
                       i, rdy, wren, addr, wrdata);
                errors++;
            end
        end

        // verify init returns to IDLE (rdy=1, wren=0)
        @(negedge clk);
        if (rdy !== 1'b1 || wren !== 1'b0) begin
            $error("Init did not finish cleanly: rdy=%b, wren=%b", rdy, wren);
            errors++;
        end

        if (errors == 0) $display("PASS: init module passed all 256 cycles with 0 errors!");
        else $display("FAIL: init module had %0d errors.", errors);

        $stop;
    end

endmodule: tb_rtl_init
