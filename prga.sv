`timescale 1ps / 1ps
module prga(input logic clk, input logic rst_n,
            input logic en, output logic rdy,
            input logic [23:0] key,
            output logic [7:0] s_addr, input logic [7:0] s_rddata, output logic [7:0] s_wrdata, output logic s_wren,
            output logic [7:0] ct_addr, input logic [7:0] ct_rddata,
            output logic [7:0] pt_addr, input logic [7:0] pt_rddata, output logic [7:0] pt_wrdata, output logic pt_wren);

    typedef enum logic [3:0] {
        IDLE,
        GET_LEN,
        WAIT_LEN,
        SAVE_LEN,
        CHK_K,
        GET_I,
        WAIT_I,
        CALC_J,
        GET_J,
        WAIT_J,
        WRITE_I,
        WRITE_J,
        GET_PAD_CT,
        WAIT_PAD_CT,
        WRITE_PT
    } state_t;

    state_t state, next_state;

    // internal registers
    logic [7:0] i, j, msg_len;
	 logic [8:0] k;
    logic [7:0] si, sj, pad, ctk;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            i <= 8'd0;
            j <= 8'd0;
            k <= 8'd1;
            msg_len <= 8'd0;
            si <= 8'd0;
            sj <= 8'd0;
            pad <= 8'd0;
            ctk <= 8'd0;
        end else begin
            state <= next_state;
            
            case (state)
                IDLE: begin
                    i <= 8'd0;
                    j <= 8'd0;
                    k <= 8'd1;
                end
                SAVE_LEN: begin
                    msg_len <= ct_rddata; // get message length
                end
                CHK_K: begin
                    if (k <= msg_len) i <= i + 1'b1; // increment i
                end
                WAIT_I: si <= s_rddata;
                CALC_J: j <= j + si;
                WAIT_J: sj <= s_rddata;
                WAIT_PAD_CT: begin
                    pad <= s_rddata;
                    ctk <= ct_rddata;
                end
                WRITE_PT: k <= k + 1'b1;
            endcase
        end
    end

    always_comb begin
        next_state = state;
        rdy = 1'b0;
        
        s_addr = 8'd0;
        s_wrdata = 8'd0;
        s_wren = 1'b0;
        
        ct_addr = 8'd0;
        pt_addr = 8'd0;
        pt_wrdata = 8'd0;
        pt_wren = 1'b0;

        case (state)
            IDLE: begin
                rdy = 1'b1;
                if (en) next_state = GET_LEN;
            end
            
            GET_LEN: begin
                ct_addr = 8'd0;
                next_state = WAIT_LEN;
            end
            
            WAIT_LEN: begin
                ct_addr = 8'd0; // hold address
                next_state = SAVE_LEN;
            end
            
            SAVE_LEN: begin
                // write string length into PT[0]
                pt_addr = 8'd0;
                pt_wrdata = ct_rddata; 
                pt_wren = 1'b1;
                
                if (ct_rddata == 8'd0) next_state = IDLE; // empty string case
                else next_state = CHK_K;
            end
            
            CHK_K: begin
                if (k > msg_len) next_state = IDLE;
                else next_state = GET_I;
            end
            
            GET_I: begin
                s_addr = i;
                next_state = WAIT_I;
            end
            
            WAIT_I: begin
                s_addr = i;
                next_state = CALC_J;
            end
            
            CALC_J: begin
                next_state = GET_J;
            end
            
            GET_J: begin
                s_addr = j;
                next_state = WAIT_J;
            end
            
            WAIT_J: begin
                s_addr = j;
                next_state = WRITE_I;
            end
            
            WRITE_I: begin
                s_addr = i;
                s_wrdata = sj;
                s_wren = 1'b1;
                next_state = WRITE_J;
            end
            
            WRITE_J: begin
                s_addr = j;
                s_wrdata = si;
                s_wren = 1'b1;
                next_state = GET_PAD_CT;
            end
            
            GET_PAD_CT: begin
                s_addr = si + sj; // get pad from S
                ct_addr = k[7:0];      // get char from CT
                next_state = WAIT_PAD_CT;
            end
            
            WAIT_PAD_CT: begin
                s_addr = si + sj;
                ct_addr = k[7:0];
                next_state = WRITE_PT;
            end
            
            WRITE_PT: begin
                pt_addr = k[7:0];
                pt_wrdata = pad ^ ctk; // XOR decryption
                pt_wren = 1'b1;
                next_state = CHK_K;
            end
            
            default: next_state = IDLE;
        endcase
    end

endmodule: prga
