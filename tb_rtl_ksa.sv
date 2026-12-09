`timescale 1ps / 1ps
module tb_rtl_ksa();

	 logic clk;
    logic rst_n;
    logic en;
    logic rdy;
	 logic [23:0] key;
    logic [7:0] addr;
	 logic [7:0] rddata;
    logic [7:0] wrdata;
    logic wren;
	 
    // instantiate dut
    ksa dut (
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .rdy(rdy),
		  .key(key),
        .addr(addr),
		  .rddata(rddata),
        .wrdata(wrdata),
        .wren(wren)
    );
	 
	 s_mem s (.address(addr), .clock(clk), .data(wrdata), .wren(wren), .q(rddata));

    // 50MHz clock (20ns period = 20000ps, switch every 10000ps)
    initial begin
        clk = 0;
        forever #10000 clk = ~clk;
    end

	 logic [7:0] s_ref [0:255];

    task automatic compute_expected_ksa(input logic [23:0] test_key);
        logic [7:0] key_bytes [0:2];
        logic [7:0] j_ref, tmp;

        key_bytes[0] = test_key[23:16];
        key_bytes[1] = test_key[15:8];
        key_bytes[2] = test_key[7:0];

        // 1. init S[0..255]
        for (int idx = 0; idx < 256; idx++) s_ref[idx] = idx[7:0];

        // 2. ksa
        j_ref = 8'd0;
        for (int idx = 0; idx < 256; idx++) begin
            j_ref = j_ref + s_ref[idx] + key_bytes[idx % 3];
            tmp = s_ref[idx];
            s_ref[idx] = s_ref[j_ref];
            s_ref[j_ref] = tmp;
        end
    endtask
    
    initial begin
        // initial values
        rst_n = 0;
        en = 0;
		  key = 23'h33C;
		  
		  #100;
        for (int n = 0; n < 256; n++)
            s.altsyncram_component.m_default.altsyncram_inst.mem_data[n] = n;
        
        // release reset after a few cycles
        repeat(2) @(posedge clk);
		  @(negedge clk);
        rst_n = 1;

        // wait for ready
        wait (rdy === 1'b1);
        @(negedge clk); 

        // en for 1 cycle
        en = 1;
        @(negedge clk);
        en = 0;
		  
		  @(negedge clk);
        wait (rdy === 1'b1);
        repeat (5) @(negedge clk);

		  begin
            int errors = 0;
            logic [7:0] actual_byte;

            compute_expected_ksa(key);

            for (int idx = 0; idx < 256; idx++) begin
                actual_byte = s.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
                if (actual_byte !== s_ref[idx]) begin
                    $error("KSA mismatch at S[8'h%h]: expected 8'h%h, got 8'h%h",
                           idx[7:0], s_ref[idx], actual_byte);
                    errors++;
                end
            end

            if (errors == 0) $display("PASS: KSA S-array matches reference for key 24'h%h!", key);
            else $display("FAIL: KSA had %0d errors.", errors);
        end
		  
        $stop;
    end

endmodule: tb_rtl_ksa
