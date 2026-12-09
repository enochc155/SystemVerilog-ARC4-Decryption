`timescale 1ps / 1ps
module tb_rtl_prga();

	 logic clk;
    logic rst_n;
    logic en;
    logic rdy;
    logic [23:0] key;
    logic [7:0]  s_addr, s_rddata, s_wrdata;
    logic s_wren;
    logic [7:0]  ct_addr, ct_rddata;
    logic [7:0]  pt_addr, pt_rddata, pt_wrdata;
    logic pt_wren;
 
    prga dut (.clk(clk), .rst_n(rst_n), .en(en), .rdy(rdy), .key(key),
              .s_addr(s_addr), .s_rddata(s_rddata), .s_wrdata(s_wrdata), .s_wren(s_wren),
              .ct_addr(ct_addr), .ct_rddata(ct_rddata),
              .pt_addr(pt_addr), .pt_rddata(pt_rddata), .pt_wrdata(pt_wrdata), .pt_wren(pt_wren));
 
    // prga has no init/ksa inside, testbench plays the role of arc4
    // S holds post-KSA state, CT holds ciphertext, PT receives result
    s_mem  s  (.address(s_addr),  .clock(clk), .data(s_wrdata),  .wren(s_wren),  .q(s_rddata));
    ct_mem ct (.address(ct_addr), .clock(clk), .data(8'd0),      .wren(1'b0),    .q(ct_rddata));
    pt_mem pt (.address(pt_addr), .clock(clk), .data(pt_wrdata), .wren(pt_wren), .q(pt_rddata));
    
	 logic [7:0] s_ref       [0:255];
    logic [7:0] ct_copy     [0:255];
    logic [7:0] expected_pt [0:255];
	 
	 // prga expects S to be init + ksa for the key
    task load_s_after_ksa(input logic [23:0] k);
        logic [7:0] ss [0:255];
        logic [7:0] kb [0:2];
        logic [7:0] j, t;
        kb[0] = k[23:16]; kb[1] = k[15:8]; kb[2] = k[7:0];
        for (int n = 0; n < 256; n++) ss[n] = n;
				j = 8'd0;
        for (int n = 0; n < 256; n++) begin
            j = j + ss[n] + kb[n % 3];
            t = ss[n]; ss[n] = ss[j]; ss[j] = t;
        end
        for (int n = 0; n < 256; n++) begin
            s.altsyncram_component.m_default.altsyncram_inst.mem_data[n] = ss[n];
				s_ref[n] = ss[n];
		  end
    endtask
	 
	 // prga reference (uses s_ref and ct_copy to compute expected_pt)
    task compute_expected_prga();
        logic [7:0] i_ref, j_ref, tmp, pad;
        int len;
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
	 
	 task run_prga(input string memh_file, input logic [23:0] k);
		  int errors;
        int msg_len;
        logic [7:0] actual_byte;

        $display("--- Testing PRGA on %s with key 24'h%h ---", memh_file, k);
        $readmemh(memh_file, ct.altsyncram_component.m_default.altsyncram_inst.mem_data);
        load_s_after_ksa(k);
        @(negedge clk);
        key = k;
        en  = 1'b1; // 1 cycle en
        @(negedge clk);
        en  = 1'b0;
        @(negedge clk);
        wait (rdy === 1'b1); // wait until prga finish and rdy 
        repeat (5) @(negedge clk);
		  
		  // check
        errors = 0;
        for (int idx = 0; idx < 256; idx++)
            ct_copy[idx] = ct.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
        compute_expected_prga();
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

        // 2. check mutated S memory
        for (int idx = 0; idx < 256; idx++) begin
            actual_byte = s.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
            if (actual_byte !== s_ref[idx]) begin
                $error("Post-PRGA S mismatch at addr %0d: expected 8'h%h, got 8'h%h",
                       idx, s_ref[idx], actual_byte);
                errors++;
            end
        end

        $write("Decrypted Sentence: \"");
        for (int idx = 1; idx <= msg_len; idx++)
            $write("%c", pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx]);
        $display("\"");

        if (errors == 0) $display("PASS: %s PRGA output matches reference!", memh_file);
        else             $display("FAIL: %s PRGA had %0d errors.", memh_file, errors);
    endtask
	 
	 initial begin
        en = 1'b0; key = 24'd0; rst_n = 1'b0;
        #100; // delay for memory
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
 
        run_prga("test1.memh", 24'h1E4600);
        run_prga("test2.memh", 24'h000018);
 
        $stop;
    end

endmodule: tb_rtl_prga
