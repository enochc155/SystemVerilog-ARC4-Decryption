`timescale 1ps / 1ps
module doublecrack(input logic clk, input logic rst_n,
             input logic en, output logic rdy,
             output logic [23:0] key, output logic key_valid,
             output logic [7:0] ct_addr, input logic [7:0] ct_rddata);

    logic [7:0] pt_addr, pt_wrdata, pt_rddata;
    logic pt_wren;
    pt_mem pt (.address(pt_addr), .clock(clk), .data(pt_wrdata), .wren(pt_wren), .q(pt_rddata));

    // ct memories
    logic [7:0] ct1_addr, ct1_wrdata, ct1_rddata; logic ct1_wren;
    ct_mem ct1 (.address(ct1_addr), .clock(clk), .data(ct1_wrdata), .wren(ct1_wren), .q(ct1_rddata));

    logic [7:0] ct2_addr, ct2_wrdata, ct2_rddata; logic ct2_wren;
    ct_mem ct2 (.address(ct2_addr), .clock(clk), .data(ct2_wrdata), .wren(ct2_wren), .q(ct2_rddata));

    // crack 1 (even numbers)
    logic c1_en, c1_rdy, c1_valid, c1_abort;
    logic [23:0] c1_key;
    logic [7:0] c1_ct_addr, c1_ext_pt_addr, c1_ext_pt_rddata;
    crack c1 (
        .clk(clk), .rst_n(rst_n), .en(c1_en), .rdy(c1_rdy), .key(c1_key), .key_valid(c1_valid),
        .ct_addr(c1_ct_addr), .ct_rddata(ct1_rddata), .abort(c1_abort),
        .start_key(24'd0), .step_key(24'd2), .ext_pt_addr(c1_ext_pt_addr), .ext_pt_rddata(c1_ext_pt_rddata)
    );

    // crack 2 (odd numbers)
    logic c2_en, c2_rdy, c2_valid, c2_abort;
    logic [23:0] c2_key;
    logic [7:0] c2_ct_addr, c2_ext_pt_addr, c2_ext_pt_rddata;
    crack c2 (
        .clk(clk), .rst_n(rst_n), .en(c2_en), .rdy(c2_rdy), .key(c2_key), .key_valid(c2_valid),
        .ct_addr(c2_ct_addr), .ct_rddata(ct2_rddata), .abort(c2_abort),
        .start_key(24'd1), .step_key(24'd2), .ext_pt_addr(c2_ext_pt_addr), .ext_pt_rddata(c2_ext_pt_rddata)
    );

    // fsm
    typedef enum logic [2:0] { IDLE, COPY_CT, START_CRACKS, WAIT_CRACKS, COPY_PT, DONE_SUCCESS, DONE_FAIL } dc_state_t;
    dc_state_t state, next_state;

    logic [8:0] copy_idx; // 9 bits for 0-256 for 1-cycle pipeline delay
    logic [7:0] copy_idx_q;
    logic winner; // 0 = c1, 1 = c2
    logic [23:0] final_key;

    assign key = final_key;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            copy_idx <= 9'd0;
            copy_idx_q <= 8'd0;
            winner <= 1'b0;
            final_key <= 24'd0;
        end else begin
            state <= next_state;
            
            // advance pipeline index when copying memories
            if (state == COPY_CT || state == COPY_PT) begin
                copy_idx <= copy_idx + 1'b1;
                copy_idx_q <= copy_idx[7:0];
            end else begin
                copy_idx <= 9'd0;
                copy_idx_q <= 8'd0;
            end

            // set winner when one finishes
            if (state == WAIT_CRACKS) begin
                if (c1_rdy && c1_valid) begin winner <= 1'b0; final_key <= c1_key; end
                else if (c2_rdy && c2_valid) begin winner <= 1'b1; final_key <= c2_key; end
            end
        end
    end

    always_comb begin
        next_state = state;
        rdy = 0; key_valid = 0; c1_en = 0; c2_en = 0; c1_abort = 0; c2_abort = 0;
        ct_addr = 0; pt_addr = 0; pt_wrdata = 0; pt_wren = 0;
        ct1_addr = c1_ct_addr; ct1_wrdata = 0; ct1_wren = 0;
        ct2_addr = c2_ct_addr; ct2_wrdata = 0; ct2_wren = 0;
        c1_ext_pt_addr = 0; c2_ext_pt_addr = 0;

        case (state)
            IDLE: begin
                rdy = 1'b1;
                if (en) next_state = COPY_CT;
            end
            
            COPY_CT: begin
                ct_addr = copy_idx[7:0];
                ct1_addr = copy_idx_q; ct1_wrdata = ct_rddata; ct1_wren = (copy_idx > 0);
                ct2_addr = copy_idx_q; ct2_wrdata = ct_rddata; ct2_wren = (copy_idx > 0);
                if (copy_idx == 9'd256) next_state = START_CRACKS;
            end
            
            START_CRACKS: begin
                c1_en = 1'b1; c2_en = 1'b1;
                next_state = WAIT_CRACKS;
            end
            
            WAIT_CRACKS: begin
                if (c1_rdy && c1_valid) next_state = COPY_PT;
                else if (c2_rdy && c2_valid) next_state = COPY_PT;
                else if (c1_rdy && c2_rdy) next_state = DONE_FAIL;
            end
            
            COPY_PT: begin
                c1_ext_pt_addr = copy_idx[7:0];
                c2_ext_pt_addr = copy_idx[7:0];
                pt_addr = copy_idx_q;
                pt_wrdata = (winner == 1'b0) ? c1_ext_pt_rddata : c2_ext_pt_rddata;
                pt_wren = (copy_idx > 0);
                if (copy_idx == 9'd256) next_state = DONE_SUCCESS;
            end
            
            DONE_SUCCESS: begin
                rdy = 1'b1; key_valid = 1'b1;
                c1_abort = 1'b1; c2_abort = 1'b1; // stop the loser
                if (en) next_state = COPY_CT;
            end
            
            DONE_FAIL: begin
                rdy = 1'b1; key_valid = 1'b0;
                c1_abort = 1'b1; c2_abort = 1'b1;
                if (en) next_state = COPY_CT;
            end
            
            default: next_state = IDLE;
        endcase
    end

endmodule: doublecrack
