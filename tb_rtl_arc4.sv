`timescale 1ps / 1ps
module tb_rtl_arc4();

    logic clk;
    logic rst_n;
    logic en;
    logic rdy;
    logic [23:0] key;
    logic [7:0] ct_addr, ct_rddata;
    logic [7:0] pt_addr, pt_rddata, pt_wrdata;
    logic pt_wren;
 
    arc4 dut (.clk(clk), .rst_n(rst_n), .en(en), .rdy(rdy), .key(key),
              .ct_addr(ct_addr), .ct_rddata(ct_rddata),
              .pt_addr(pt_addr), .pt_rddata(pt_rddata), .pt_wrdata(pt_wrdata), .pt_wren(pt_wren));
 
    // supply CT and PT; S lives inside arc4 (dut.s)
    ct_mem ct (.address(ct_addr), .clock(clk), .data(8'd0),      .wren(1'b0),    .q(ct_rddata));
    pt_mem pt (.address(pt_addr), .clock(clk), .data(pt_wrdata), .wren(pt_wren), .q(pt_rddata));
    
	 logic [7:0] s_ref       [0:255];
    logic [7:0] ct_copy     [0:255];
    logic [7:0] expected_pt [0:255];
	 
	 task compute_expected_arc4(input logic [23:0] k);
        logic [7:0] kb [0:2];
        logic [7:0] i_ref, j_ref, tmp, pad;
        int len;

        kb[0] = k[23:16]; kb[1] = k[15:8]; kb[2] = k[7:0];

        // 1. init
        for (int n = 0; n < 256; n++) s_ref[n] = n[7:0];

        // 2. ksa
        j_ref = 8'd0;
        for (int n = 0; n < 256; n++) begin
            j_ref = j_ref + s_ref[n] + kb[n % 3];
            tmp = s_ref[n]; 
				s_ref[n] = s_ref[j_ref]; 
				s_ref[j_ref] = tmp;
        end

        // 3. prga + xor
        len = ct_copy[0];
        expected_pt[0] = len[7:0];
        i_ref = 8'd0;
        j_ref = 8'd0;
        for (int m = 1; m <= len; m++) begin
            i_ref = i_ref + 8'd1;
            j_ref = j_ref + s_ref[i_ref];
            tmp = s_ref[i_ref]; 
				s_ref[i_ref] = s_ref[j_ref]; 
				s_ref[j_ref] = tmp;
            pad = s_ref[s_ref[i_ref] + s_ref[j_ref]];
            expected_pt[m] = pad ^ ct_copy[m];
        end
    endtask
	 
	 // 50 MHz clock
    initial begin
        clk = 1'b0;
        forever #10000 clk = ~clk;
    end
	 
	 task run_arc4(input string memh_file, input logic [23:0] k);
        int errors;
        int msg_len;
        logic [7:0] actual_byte;

        $display("--- Testing ARC4 on %s with key 24'h%h ---", memh_file, k);
        $readmemh(memh_file, ct.altsyncram_component.m_default.altsyncram_inst.mem_data);
        @(negedge clk);
        key = k; // key valid only together with en
        en  = 1'b1;
        @(negedge clk);
        en  = 1'b0;
        key = ~k; // unassert k, check if arc4 latched key
        @(negedge clk);
        wait (rdy === 1'b1); // wait for arc4 finish and rdy 
        repeat (5) @(negedge clk);

        // check
        errors = 0;
        for (int idx = 0; idx < 256; idx++)
            ct_copy[idx] = ct.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
        compute_expected_arc4(k);
        msg_len = expected_pt[0];

        // 1. check PT memory
        for (int idx = 0; idx <= msg_len; idx++) begin
            actual_byte = pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
            if (actual_byte !== expected_pt[idx]) begin
                $error("PT mismatch at addr %0d: expected 8'h%h, got 8'h%h",
                       idx, expected_pt[idx], actual_byte);
                errors++;
            end
        end

        // 2. check internal S memory
        for (int idx = 0; idx < 256; idx++) begin
            actual_byte = dut.s.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
            if (actual_byte !== s_ref[idx]) begin
                $error("S mismatch at addr %0d: expected 8'h%h, got 8'h%h",
                       idx, s_ref[idx], actual_byte);
                errors++;
            end
        end

        $write("Decrypted Sentence: \"");
        for (int idx = 1; idx <= msg_len; idx++)
            $write("%c", pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx]);
        $display("\"");

        if (errors == 0) $display("PASS: %s ARC4 output matches reference!", memh_file);
        else             $display("FAIL: %s ARC4 had %0d errors.", memh_file, errors);
    endtask
	 
	 
	 initial begin
        en = 1'b0; key = 24'd0; rst_n = 1'b0;
        #100; // delay for memory
		  
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
 
        run_arc4("test1.memh", 24'h1E4600);
        run_arc4("test2.memh", 24'h000018);
 
        $stop;
    end

endmodule: tb_rtl_arc4
