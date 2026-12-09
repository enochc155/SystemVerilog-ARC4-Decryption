`timescale 1ps / 1ps
module crack(input logic clk, input logic rst_n,
             input logic en, output logic rdy,
             output logic [23:0] key, output logic key_valid,
             output logic [7:0] ct_addr, input logic [7:0] ct_rddata,
             input logic abort,
             input logic [23:0] start_key,
             input logic [23:0] step_key,
             input logic [7:0] ext_pt_addr,
             output logic [7:0] ext_pt_rddata);

    logic [7:0] pt_addr, pt_wrdata, pt_rddata;
    logic pt_wren;

    pt_mem pt (
        .address(pt_addr), .clock(clk), .data(pt_wrdata), .wren(pt_wren), .q(pt_rddata)
    );

    // interconnect PT reads output to doublecrack
    assign ext_pt_rddata = pt_rddata;

    logic arc4_en, arc4_rdy;
    logic [7:0] arc4_ct_addr, arc4_pt_addr, arc4_pt_wrdata;
    logic arc4_pt_wren;

    assign ct_addr = arc4_ct_addr; 
    
    logic [23:0] current_key;
    assign key = current_key;

    arc4 a4 (
        .clk(clk), .rst_n(rst_n), .en(arc4_en), .rdy(arc4_rdy),
        .key(current_key),
        .ct_addr(arc4_ct_addr), .ct_rddata(ct_rddata),
        .pt_addr(arc4_pt_addr), .pt_rddata(pt_rddata), .pt_wrdata(arc4_pt_wrdata), .pt_wren(arc4_pt_wren)
    );

    typedef enum logic [2:0] { IDLE, START_ARC4, WAIT_ARC4, CHECK_MEM, DONE } crack_state_t;
    crack_state_t state, next_state;
    
    logic [7:0] chk_addr, msg_len;
    logic valid_flag;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            current_key <= 24'd0;
            chk_addr <= 8'd0;
            msg_len <= 8'd0;
            valid_flag <= 1'b0;
        end else if (abort) begin
            state <= IDLE;
        end else begin
            state <= next_state;
            
            if ((state == IDLE || state == DONE) && en) begin
                current_key <= start_key; // start at assigned offset
                valid_flag <= 1'b0;
            end
            
            if (state == WAIT_ARC4 && arc4_rdy) chk_addr <= 8'd0;
            
            if (state == CHECK_MEM) begin
                chk_addr <= chk_addr + 1'b1;
                
                if (chk_addr == 8'd1) msg_len <= pt_rddata;
                
                if (chk_addr > 8'd1 && (pt_rddata < 8'h20 || pt_rddata > 8'h7E)) begin
                    // Try next key safely without 24-bit overflow
                    if ({1'b0, current_key} + {1'b0, step_key} > 25'hFFFFFF) begin
                        // Out of bounds, let FSM move to DONE
                    end else begin
                        current_key <= current_key + step_key; 
                    end
                end
                
                if (chk_addr > 8'd1 && (pt_rddata >= 8'h20 && pt_rddata <= 8'h7E) && ((chk_addr - 1'b1) == msg_len)) begin
                    valid_flag <= 1'b1;
                end
                if (chk_addr == 8'd1 && pt_rddata == 8'd0) valid_flag <= 1'b1; // empty string
            end
        end
    end

    always_comb begin
        next_state = state;
        rdy = 1'b0; key_valid = 1'b0; arc4_en = 1'b0;
        pt_addr = 8'd0; pt_wrdata = 8'd0; pt_wren = 1'b0;

        case (state)
            IDLE: begin
                rdy = 1'b1;
                if (en) next_state = START_ARC4;
            end
            START_ARC4: begin
                arc4_en = 1'b1; 
                next_state = WAIT_ARC4;
            end
            WAIT_ARC4: begin
                if (arc4_rdy) next_state = CHECK_MEM;
            end
            CHECK_MEM: begin
                if (chk_addr > 8'd1 && (pt_rddata < 8'h20 || pt_rddata > 8'h7E)) begin
                    if ({1'b0, current_key} + {1'b0, step_key} > 25'hFFFFFF) next_state = DONE; 
                    else next_state = START_ARC4;
                end else if (chk_addr > 8'd1 && ((chk_addr - 1'b1) == msg_len)) begin
                    next_state = DONE;
                end else if (chk_addr == 8'd1 && pt_rddata == 8'd0) begin
                    next_state = DONE;
                end
            end
            DONE: begin
                rdy = 1'b1;
                key_valid = valid_flag;
                if (en) next_state = START_ARC4;
            end
            default: next_state = IDLE;
        endcase

        if (state == START_ARC4 || state == WAIT_ARC4) begin
            pt_addr = arc4_pt_addr; pt_wrdata = arc4_pt_wrdata; pt_wren = arc4_pt_wren;
        end else if (state == CHECK_MEM) begin
            pt_addr = chk_addr; 
        end else begin
            pt_addr = ext_pt_addr; // doublecrack can read it when DONE
        end
    end

endmodule: crack
