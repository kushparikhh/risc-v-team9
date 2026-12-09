//Drives the Basys 3 4-digit 7-segment display (common anode: segments and anodes are active-low)
//Digit codes: 0-9 = numbers, 4'hA = minus sign, anything else = blank
module seg7_display (
    input logic clk, //25 MHz
    input logic [3:0] digits [3:0], //Four BCD digits
    input logic dashes, //When equal to 1 display show "----"
    output logic [6:0] seg, //{g,f,e,d,c,b,a}, active-low
    output logic [3:0] an, //digit enables, active-low
    output logic dp //decimal point, active-low
);

    logic [16:0] refresh; //each digit lit for 2^15 cycles = 1.3 ms
    logic [1:0] sel;
    logic [3:0] value;

    always_ff @(posedge clk) refresh <= refresh + 1;
    assign sel = refresh[16:15];

    assign an = ~(4'b0001 << sel); //turn on one digit
    assign value = digits[sel];
    assign dp = 1'b1; //decimal point off

    always_comb begin
        if (dashes) seg = 7'b0111111; //only segment g (middle segment)
        else begin
            case (value)
                4'd0: seg = 7'b1000000;
                4'd1: seg = 7'b1111001;
                4'd2: seg = 7'b0100100;
                4'd3: seg = 7'b0110000;
                4'd4: seg = 7'b0011001;
                4'd5: seg = 7'b0010010;
                4'd6: seg = 7'b0000010;
                4'd7: seg = 7'b1111000;
                4'd8: seg = 7'b0000000;
                4'd9: seg = 7'b0010000;
                4'hA: seg = 7'b0111111; //minus sign: only segment g
                default: seg = 7'b1111111; //blank
            endcase
        end
    end

endmodule
