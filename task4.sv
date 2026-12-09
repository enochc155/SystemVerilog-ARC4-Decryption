// Board I/O (DE10-Lite): CLOCK_50 is the 50 MHz clock and KEY[1] is the
// active-low reset (KEY[0] is unused). Keep these port names: the provided
// settings/DE10_Lite.qsf assigns them to the board's pins.
`timescale 1ps / 1ps
module task4(input logic CLOCK_50, input logic [1:0] KEY, input logic [9:0] SW,
             output logic [6:0] HEX0, output logic [6:0] HEX1, output logic [6:0] HEX2,
             output logic [6:0] HEX3, output logic [6:0] HEX4, output logic [6:0] HEX5,
             output logic [9:0] LEDR);

    logic clk;
    logic rst_n;
    assign clk = CLOCK_50;
    assign rst_n = KEY[1];
    assign LEDR = 10'b0;

    // memory interconnects
    logic [7:0] ct_addr, ct_rddata;

    // crack interconnects
    logic c_en, c_rdy, c_key_valid;
    logic [23:0] c_key;

    // instantiate CT Memory 
    ct_mem ct (
        .address(ct_addr), .clock(clk), .data(8'd0), .wren(1'b0), .q(ct_rddata)
    );

    // instantiate crack
    crack c (
		  .clk(clk), .rst_n(rst_n), .en(c_en), .rdy(c_rdy),
        .key(c_key), .key_valid(c_key_valid), .ct_addr(ct_addr), .ct_rddata(ct_rddata)
    );

    // fsm
    typedef enum logic [1:0] {
        T_IDLE,
        T_START,        // 1 cycle en high
        T_RUNNING,
        T_DONE
    } task4_state_t;
 
    task4_state_t t_state, t_next_state;
 
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) t_state <= T_IDLE;
        else t_state <= t_next_state;
    end
 
	 // enable only based on START state
    assign c_en = (t_state == T_START);
 
    always_comb begin
        t_next_state = t_state;
        case (t_state)
            T_IDLE:    if (c_rdy) t_next_state = T_START;
            T_START:              t_next_state = T_RUNNING;
            T_RUNNING: if (c_rdy) t_next_state = T_DONE;
            T_DONE:               t_next_state = T_DONE;
            default:              t_next_state = T_IDLE;
        endcase
    end

    // hex display decoder
    function automatic logic [6:0] seg7(input logic [3:0] nibble);
        case (nibble)
            4'h0: return 7'b1000000; 4'h1: return 7'b1111001; 4'h2: return 7'b0100100;
            4'h3: return 7'b0110000; 4'h4: return 7'b0011001; 4'h5: return 7'b0010010;
            4'h6: return 7'b0000010; 4'h7: return 7'b1111000; 4'h8: return 7'b0000000;
            4'h9: return 7'b0010000; 4'hA: return 7'b0001000; 4'hB: return 7'b0000011;
            4'hC: return 7'b1000110; 4'hD: return 7'b0100001; 4'hE: return 7'b0000110;
            4'hF: return 7'b0001110; default: return 7'b1111111;
        endcase
    endfunction

    // display output
    always_comb begin
        if (t_state != T_DONE) begin
            HEX0 = 7'b1111111; HEX1 = 7'b1111111; HEX2 = 7'b1111111;
            HEX3 = 7'b1111111; HEX4 = 7'b1111111; HEX5 = 7'b1111111;
        end else if (!c_key_valid) begin
            HEX0 = 7'b0111111; HEX1 = 7'b0111111; HEX2 = 7'b0111111;
            HEX3 = 7'b0111111; HEX4 = 7'b0111111; HEX5 = 7'b0111111;
        end else begin
            HEX5 = seg7(c_key[23:20]); HEX4 = seg7(c_key[19:16]); HEX3 = seg7(c_key[15:12]);
            HEX2 = seg7(c_key[11:8]);  HEX1 = seg7(c_key[7:4]);   HEX0 = seg7(c_key[3:0]);
        end
    end

endmodule: task4
