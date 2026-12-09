`timescale 1ps / 1ps
module ksa(input logic clk, input logic rst_n,
           input logic en, output logic rdy,
           input logic [23:0] key,
           output logic [7:0] addr, input logic [7:0] rddata, output logic [7:0] wrdata, output logic wren);

    typedef enum logic [3:0] {
        IDLE,
        GET_I,
        WAIT_I,
        CALC_J,
        WAIT_J,
        WRITE_I,
        WRITE_J,
        INC_I
    } state_t;

    state_t state, next_state;

    logic [7:0] i, j;
    logic [7:0] si, sj;
    logic [1:0] k_idx; // 'i mod 3'
    logic [7:0] key_byte;
	 logic [23:0] key_r;

    // big-endian indexing
    always_comb begin
        if (k_idx == 2'd0)      key_byte = key_r[23:16];
        else if (k_idx == 2'd1) key_byte = key_r[15:8];
        else                    key_byte = key_r[7:0];
    end

    // data paths and state updates
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
				key_r <= 0;
            i <= 8'd0;
            j <= 8'd0;
            si <= 8'd0;
            sj <= 8'd0;
            k_idx <= 2'd0;
        end else begin
            state <= next_state;
            
            case (state)
                IDLE: begin
                    i <= 8'd0;
                    j <= 8'd0;
                    k_idx <= 2'd0;
						  if (en) key_r <= key;
                end
                
                WAIT_I: begin
                    si <= rddata; // get S[i]
                end
                
                CALC_J: begin
                    j <= j + si + key_byte; // update j
                end
                
                WAIT_J: begin
                    sj <= rddata; // get S[j]
                end
                
                INC_I: begin
                    i <= i + 1'b1;
                    // mod 3 counter for key byte
                    k_idx <= (k_idx == 2'd2) ? 2'd0 : k_idx + 1'b1;
                end
            endcase
        end
    end

    // next state and RAM control outputs
    always_comb begin
        next_state = state;
        rdy = 1'b0;
        wren = 1'b0;
        addr = 8'd0;
        wrdata = 8'd0;

        case (state)
            IDLE: begin
                rdy = 1'b1;
                if (en) next_state = GET_I;
            end
            
            GET_I: begin
                addr = i;
                next_state = WAIT_I;
            end
            
            WAIT_I: begin
                addr = i; // hold address
                next_state = CALC_J;
            end
            
            CALC_J: begin
                // predict next j for address since 'j' register updates at end of cycle
                addr = j + si + key_byte; 
                next_state = WAIT_J;
            end
            
            WAIT_J: begin
                addr = j;
                next_state = WRITE_I;
            end
            
            WRITE_I: begin
                wren = 1'b1;
                addr = i;
                wrdata = sj; // write S[j] into i
                next_state = WRITE_J;
            end
            
            WRITE_J: begin
                wren = 1'b1;
                addr = j;
                wrdata = si; // write S[i] into j
                next_state = INC_I;
            end
            
            INC_I: begin
                if (i == 8'd255) begin
                    next_state = IDLE;
                end else begin
                    next_state = GET_I;
                end
            end
            
            default: next_state = IDLE;
        endcase
    end

endmodule: ksa
