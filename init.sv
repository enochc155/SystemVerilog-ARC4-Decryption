module init(input logic clk, input logic rst_n,
            input logic en, output logic rdy,
            output logic [7:0] addr, output logic [7:0] wrdata, output logic wren);

	typedef enum logic [1:0] {
			IDLE, 
			INIT_LOOP
		} state_t;
    
		state_t state, next_state;
	
	logic [7:0] counter;
	
	always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            counter <= 8'd0;
        end else begin
            state <= next_state;
            
            // increment counter during write loop, otherwise reset counter
            if (state == INIT_LOOP) begin
                counter <= counter + 1'b1;
            end else begin
                counter <= 8'd0;
            end
        end
    end


    always_comb begin
        // defaults
        next_state = state;
        rdy = 1'b0;
        wren = 1'b0;
        addr = 8'd0;
        wrdata = 8'd0;

        case (state)
            IDLE: begin
                rdy = 1'b1; // signify module ready to accept request
                if (en) begin
                    next_state = INIT_LOOP;
                end
            end
            
            INIT_LOOP: begin
                wren = 1'b1;
                addr = counter;
                wrdata = counter;
                
                // when at 255, done write, return to IDLE next cycle
                if (counter == 8'd255) begin
                    next_state = IDLE;
                end
            end
            
            default: next_state = IDLE;
        endcase
    end

endmodule: init