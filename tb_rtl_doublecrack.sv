`timescale 1ps / 1ps
module tb_rtl_doublecrack();

	 logic clk;
    logic rst_n;
    logic en;
    logic rdy;
    logic [23:0] key;
    logic key_valid;
    logic [7:0] ct_addr;
    logic [7:0] ct_rddata;

    // instantiate CT memory for doublecrack to copy from
    ct_mem ct (
        .address(ct_addr),
        .clock(clk),
        .data(8'd0),
        .wren(1'b0),
        .q(ct_rddata)
    );

    // instantiate dut
    doublecrack dut (
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .rdy(rdy),
        .key(key),
        .key_valid(key_valid),
        .ct_addr(ct_addr),
        .ct_rddata(ct_rddata)
    );

    // 50 MHz clock
    initial begin
        clk = 1'b0;
        forever #10000 clk = ~clk;
    end
	 
	 logic [7:0] ct_copy     [0:255];
    logic [7:0] expected_pt [0:255];

    task automatic compute_expected_pt(input logic [23:0] test_key);
        logic [7:0] s_ref [0:255];
        logic [7:0] key_bytes [0:2];
        logic [7:0] i_ref, j_ref, tmp, pad;
        int len;

        key_bytes[0] = test_key[23:16];
        key_bytes[1] = test_key[15:8];
        key_bytes[2] = test_key[7:0];

        // 1. init
        for (int idx = 0; idx < 256; idx++) s_ref[idx] = idx[7:0];

        // 2. ksa
        j_ref = 8'd0;
        for (int idx = 0; idx < 256; idx++) begin
            j_ref = j_ref + s_ref[idx] + key_bytes[idx % 3];
            tmp = s_ref[idx];
				s_ref[idx] = s_ref[j_ref];
				s_ref[j_ref] = tmp;
        end

        // 3. prga + xor
        len = ct_copy[0];
        expected_pt[0] = len[7:0];
        i_ref = 8'd0;
        j_ref = 8'd0;
        for (int k = 1; k <= len; k++) begin
            i_ref = i_ref + 8'd1;
            j_ref = j_ref + s_ref[i_ref];
            tmp = s_ref[i_ref];
				s_ref[i_ref] = s_ref[j_ref];
				s_ref[j_ref] = tmp;
            pad = s_ref[s_ref[i_ref] + s_ref[j_ref]];
            expected_pt[k] = pad ^ ct_copy[k];
        end
    endtask
    
    initial begin
        rst_n = 1'b0; // reset
        en = 1'b0;
        
        #100; // delay for memory
        
        // load test2
        $readmemh("test2.memh", ct.altsyncram_component.m_default.altsyncram_inst.mem_data);

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1; // release reset

        // wait for doublecrack rdy
        wait(rdy == 1'b1);
        
        // pulse enable
        @(negedge clk);
        en = 1'b1;
        @(negedge clk);
        en = 1'b0;

        // wait for doublecrack finish and return rdy
        wait (rdy === 1'b1);

        // check: shared PT, winning core PT, ASCII, reference ARC4 
        begin
            int errors = 0;
            int msg_len;
            logic [7:0] shared_byte, core_byte;

            for (int idx = 0; idx < 256; idx++)
                ct_copy[idx] = ct.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];

            compute_expected_pt(key);
            msg_len = expected_pt[0];

            if (key_valid !== 1'b1) begin
                $error("FAIL: key_valid is 0! Expected a valid key.");
                errors++;
            end

            for (int idx = 0; idx <= msg_len; idx++) begin
                shared_byte = dut.pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];

                // even keys cracked by c1, odd keys by c2
                if (key[0] == 1'b0)
                    core_byte = dut.c1.pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
                else
                    core_byte = dut.c2.pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];

                if (shared_byte !== expected_pt[idx]) begin
                    $error("Shared PT mismatch at addr %0d: expected 8'h%h, got 8'h%h",
                           idx, expected_pt[idx], shared_byte);
                    errors++;
                end
                if (core_byte !== expected_pt[idx]) begin
                    $error("Winning core PT mismatch at addr %0d: expected 8'h%h, got 8'h%h",
                           idx, expected_pt[idx], core_byte);
                    errors++;
                end
                if (idx >= 1 && (shared_byte < 8'h20 || shared_byte > 8'h7E)) begin
                    $error("Non-ASCII byte at addr %0d: 8'h%h", idx, shared_byte);
                    errors++;
                end
            end

            $display("Final Key: 24'h%h (cracked by core %0d), Valid: %b",
                     key, (key[0] == 1'b0) ? 1 : 2, key_valid);
            $write("Decrypted Sentence: \"");
            for (int idx = 1; idx <= msg_len; idx++)
                $write("%c", dut.pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx]);
            $display("\"");

            if (errors == 0) $display("PASS: doublecrack test passed with 0 errors!");
            else             $display("FAIL: doublecrack test had %0d errors.", errors);
        end
		  
        $stop;
    end

endmodule: tb_rtl_doublecrack
