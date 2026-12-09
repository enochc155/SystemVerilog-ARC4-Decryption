// Board I/O (DE10-Lite): CLOCK_50 is the 50 MHz clock and KEY[1] is the
// active-low reset (KEY[0] is unused). Keep these port names: the provided
// settings/DE10_Lite.qsf assigns them to the board's pins.
`timescale 1ps / 1ps
module task3(input logic CLOCK_50, input logic [1:0] KEY, input logic [9:0] SW,
             output logic [6:0] HEX0, output logic [6:0] HEX1, output logic [6:0] HEX2,
             output logic [6:0] HEX3, output logic [6:0] HEX4, output logic [6:0] HEX5,
             output logic [9:0] LEDR);

    logic clk;
    logic rst_n;
    assign clk = CLOCK_50;
    assign rst_n = KEY[1];

    // blank
    assign HEX0 = 7'b1111111;
    assign HEX1 = 7'b1111111;
    assign HEX2 = 7'b1111111;
    assign HEX3 = 7'b1111111;
    assign HEX4 = 7'b1111111;
    assign HEX5 = 7'b1111111;
    assign LEDR = 10'b0;

    // memory interconnects
    logic [7:0] ct_addr, ct_rddata;
    logic [7:0] pt_addr, pt_wrdata, pt_rddata;
    logic pt_wren;

    // ARC4 signals
    logic arc4_en, arc4_rdy;
    logic [23:0] cipher_key;

    // concatenate 14 zeroes to the 10 switch bits
    assign cipher_key = {14'd0, SW[9:0]};

    // instantiate CT memory
    ct_mem ct (
        .address(ct_addr), .clock(clk), .data(8'd0), .wren(1'b0), .q(ct_rddata)
    );

    // instantiate PT Memory 
    pt_mem pt (
        .address(pt_addr), .clock(clk), .data(pt_wrdata), .wren(pt_wren), .q(pt_rddata) 
    );

    // instantiate ARC4 
    arc4 a4 (
        .clk(clk), .rst_n(rst_n), .en(arc4_en), .rdy(arc4_rdy),
        .key(cipher_key),
        .ct_addr(ct_addr), .ct_rddata(ct_rddata),
        .pt_addr(pt_addr), .pt_rddata(pt_rddata), .pt_wrdata(pt_wrdata), .pt_wren(pt_wren)
    );

    // controller to run ARC4 once
    logic has_run;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            has_run <= 1'b0;
            arc4_en <= 1'b0;
        end else begin
            if (!has_run && arc4_rdy) begin
                arc4_en <= 1'b1;
                has_run <= 1'b1;
            end else begin
                arc4_en <= 1'b0;
            end
        end
    end

endmodule: task3
