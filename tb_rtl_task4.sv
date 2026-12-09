`timescale 1ps / 1ps
module tb_rtl_task4();

	 logic clk;
    logic [1:0]  KEY;
    logic [9:0]  SW;
    logic [6:0]  HEX [5:0];
    logic [9:0]  LEDR;
 
    task4 dut (
        .CLOCK_50(clk), .KEY(KEY), .SW(SW),
        .HEX0(HEX[0]), .HEX1(HEX[1]), .HEX2(HEX[2]),
        .HEX3(HEX[3]), .HEX4(HEX[4]), .HEX5(HEX[5]),
        .LEDR(LEDR)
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
        SW  = 10'h000; 
        KEY = 2'b00; // reset
        
        #100; // delay for memory
        
        // write CT memory with test2
        $readmemh("test2.memh", dut.ct.altsyncram_component.m_default.altsyncram_inst.mem_data);
 
        repeat (2) @(posedge clk);
        @(negedge clk);
        KEY = 2'b11; // release reset
 
        // wait for HEX0 to display a key digit
        wait (HEX[0] !== 7'h7F);
		  
		  begin
            int errors = 0;
            int msg_len;
            logic [7:0] actual_byte;

            // 1. copy CT and compute expected PT using the found key
            for (int idx = 0; idx < 256; idx++)
                ct_copy[idx] = dut.ct.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];
            
            compute_expected_pt(dut.c_key);
            msg_len = expected_pt[0];

            // 2. verify key_valid is high (assuming valid crack)
            if (dut.c_key_valid !== 1'b1) begin 
                $error("FAIL: key_valid is 0! Expected a valid key.");
                errors++;
            end

            // 3. verify PT matches ARC4 math and is all readable ASCII
            for (int idx = 0; idx <= msg_len; idx++) begin
                actual_byte = dut.c.pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx];

                if (actual_byte !== expected_pt[idx]) begin
                    $error("PT mismatch at addr %0d: expected 8'h%h, got 8'h%h", idx, expected_pt[idx], actual_byte);
                    errors++;
                end
                if (idx >= 1 && (actual_byte < 8'h20 || actual_byte > 8'h7E)) begin
                    $error("Non-ASCII byte at addr %0d: 8'h%h", idx, actual_byte);
                    errors++;
                end
            end

            // 4. print discovered key and sentence
            $display("Discovered Key: 24'h%h", dut.c_key);
            $write("Decrypted Sentence: \"");
            for (int idx = 1; idx <= msg_len; idx++)
                $write("%c", dut.c.pt.altsyncram_component.m_default.altsyncram_inst.mem_data[idx]);
            $display("\"");

            if (errors == 0) $display("PASS: Decryption is valid ASCII and matches ARC4 reference!");
            else             $display("FAIL: %0d errors found.", errors);
        end
        
        $stop;
    end

endmodule: tb_rtl_task4
