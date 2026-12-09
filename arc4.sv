`timescale 1ps / 1ps
module arc4(input logic clk, input logic rst_n,
            input logic en, output logic rdy,
            input logic [23:0] key,
            output logic [7:0] ct_addr, input logic [7:0] ct_rddata,
            output logic [7:0] pt_addr, input logic [7:0] pt_rddata, output logic [7:0] pt_wrdata, output logic pt_wren);

    logic [7:0] s_addr, s_wrdata, s_rddata;
    logic s_wren;
	 logic [23:0] key_r;

    // interconnect signals
    logic init_en, init_rdy, init_wren;
    logic [7:0] init_addr, init_wrdata;

    logic ksa_en, ksa_rdy, ksa_wren;
    logic [7:0] ksa_addr, ksa_wrdata;

    logic prga_en, prga_rdy, prga_wren;
    logic [7:0] prga_s_addr, prga_s_wrdata;

    // instantiations
    s_mem s (
        .address(s_addr), .clock(clk), .data(s_wrdata), .wren(s_wren), .q(s_rddata)
    );

    init i (
        .clk(clk), .rst_n(rst_n), .en(init_en), .rdy(init_rdy),
        .addr(init_addr), .wrdata(init_wrdata), .wren(init_wren)
    );

    ksa k (
        .clk(clk), .rst_n(rst_n), .en(ksa_en), .rdy(ksa_rdy),
        .key(key_r), .addr(ksa_addr), .rddata(s_rddata),
        .wrdata(ksa_wrdata), .wren(ksa_wren)
    );

    prga p (
        .clk(clk), .rst_n(rst_n), .en(prga_en), .rdy(prga_rdy),
        .key(key_r), 
        .s_addr(prga_s_addr), .s_rddata(s_rddata), .s_wrdata(prga_s_wrdata), .s_wren(prga_wren),
        .ct_addr(ct_addr), .ct_rddata(ct_rddata),
        .pt_addr(pt_addr), .pt_rddata(pt_rddata), .pt_wrdata(pt_wrdata), .pt_wren(pt_wren) 
    );

    // fsm
    typedef enum logic [2:0] {
        IDLE,
        INIT_RUN,
        INIT_WAIT,
        KSA_RUN,
        KSA_WAIT,
        PRGA_RUN,
        PRGA_WAIT
    } arc4_state_t;

    arc4_state_t state, next_state;
	 
	 always_ff @(posedge clk or negedge rst_n) begin
		  if (!rst_n) key_r <= 24'd0;
		  else if (state == IDLE && en) key_r <= key;
	 end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= IDLE;
        else state <= next_state;
    end

	 assign rdy = (state == IDLE);
	 assign init_en  = (state == INIT_RUN);
    assign ksa_en   = (state == KSA_RUN);
    assign prga_en  = (state == PRGA_RUN);
	 
    always_comb begin
        next_state = state;

        case (state)
            IDLE: begin
                if (en) next_state = INIT_RUN;
            end
            INIT_RUN: begin
                next_state = INIT_WAIT;
            end
            INIT_WAIT: begin
                if (init_rdy) next_state = KSA_RUN;
            end
            KSA_RUN: begin
                next_state = KSA_WAIT;
            end
            KSA_WAIT: begin
                if (ksa_rdy) next_state = PRGA_RUN;
            end
            PRGA_RUN: begin
                next_state = PRGA_WAIT;
            end
            PRGA_WAIT: begin
                if (prga_rdy) next_state = IDLE;
            end
            default: next_state = IDLE;
        endcase
    end

    // S memory access mux 
    always_comb begin
        if (state == INIT_RUN || state == INIT_WAIT) begin
            s_addr   = init_addr;
            s_wrdata = init_wrdata;
            s_wren   = init_wren;
        end else if (state == KSA_RUN || state == KSA_WAIT) begin
            s_addr   = ksa_addr;
            s_wrdata = ksa_wrdata;
            s_wren   = ksa_wren;
        end else begin
            s_addr   = prga_s_addr;
            s_wrdata = prga_s_wrdata;
            s_wren   = prga_wren;
        end
    end

endmodule: arc4
