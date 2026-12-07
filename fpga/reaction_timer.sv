//Reaction timer for the F1 game
//Starts when the lights go out (a0 goes 0xFF -> 0x00), stops when the button is pressed.
//Counts milliseconds directly in BCD (4 decimal digits, max 9999 ms).
//Pressing before lights out causes a jump start wich displays dashes on the 70seg display
module reaction_timer #(
    parameter CYCLES_PER_MS = 25000 //25 MHz clock
)(
    input logic clk,
    input logic rst,
    input logic [7:0] lights, //a0[7:0] from the CPU
    input logic btn, //Reaction button from the board
    output logic [3:0] digits [3:0], //Four BCD digits, digits[0] = ones
    output logic jump_start //When equal to 1 button was pressed too early
);

    logic [7:0] lights_prev;
    logic [2:0] btn_sync; //2 bits to synchronise and 1 to detect the edge
    logic btn_press;
    logic lights_out; //Used to start counting
    logic running;
    logic [$clog2(CYCLES_PER_MS)-1:0] ms_count; //$clog2 = Ceiling of log 2, giving num of bit requireed to count up to the value of cycles per MS
    logic ms_tick;
    
    logic [3:0] digits_next [3:0];
    logic carry; //Carry rippling through the digits
    logic overflow; //Carry out of the top digit. Indicates 9999 was passed

    //Synchronise the button to the clock and detect the moment it is pressed
    always_ff @(posedge clk) begin
        btn_sync <= {btn_sync[1:0], btn};
    end
    assign btn_press = btn_sync[1] & ~btn_sync[2]; //Essentially saying button was pressed no and not pressed in the previous clock cycle
    
    //Lights out = all 8 on last cycle, all off now
    assign lights_out = (lights_prev == 8'hFF) && (lights == 8'h00);

    //1 ms tick while the timer is running
    assign ms_tick = running && (ms_count == CYCLES_PER_MS - 1);
    
    //BCD adder. Digit that is 9 becomes 0 and passes the carry on, otherwise it increments and the carry stops.
    always_comb begin
        carry = 1'b1;
        for (int i = 0; i < 4; i++) begin
            if (carry && digits[i] == 4'd9) digits_next[i] = 4'd0; //carry continues
            else if (carry) begin
                digits_next[i] = digits[i] + 4'd1;
                carry = 1'b0;
            end
            else digits_next[i] = digits[i];
        end
        overflow = carry; //Still carrying after the top digit. 9999 + 1
    end

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            lights_prev <= 0;
            running <= 0;
            ms_count <= 0;
            jump_start <= 0;
            digits[0] <= 0; 
            digits[1] <= 0; 
            digits[2] <= 0; 
            digits[3] <= 0;
        end
        else begin
            lights_prev <= lights;

            //Lights_out, clear display and start counting 
            if (lights_out) begin
                running <= 1;
                ms_count <= 0;
                jump_start <= 0;
                digits[0] <= 0; 
                digits[1] <= 0; 
                digits[2] <= 0; 
                digits[3] <= 0;
            end
            else if (running) begin
                //Millisecond counter
                ms_count <= ms_tick ? 0 : ms_count + 1;
                if (btn_press) running <= 0; //Reaction, therefore, digits hold the result
                else if (ms_tick) begin
                    if (overflow) running <= 0; //9999 ms reached so top running
                    else digits <= digits_next;
                end       
            end
            else if (btn_press && lights != 8'h00) jump_start <= 1; //Rressed while lights still on
        end
    end

endmodule
