//Binary to BCD converter, so binary values can be shown on the 7-segment display
//Extends the lab version from 8 bits and 3 digits to 14 bits and 4 digits
module bin2bcd (
    input logic [13:0] x, //Value to be converted, 0-9999
    output logic [15:0] BCD //BCD digits [3:0] is units
);

    //Concatenation of input and output
    logic [29:0] result; // = Bits in x + 4 * no of digits
    integer i;

    always_comb
    begin
        result[29:0] = 0;
        result[13:0] = x; //Bottom 14 bits has input value

        for (i=0; i<14; i=i+1) begin
            //Check if unit digit >= 5
            if (result[17:14] >= 5)
                result[17:14] = result[17:14] + 4'd3;

            //Check if ten digit >= 5
            if (result[21:18] >= 5)
                result[21:18] = result[21:18] + 4'd3;

            //Check if hundred digit >= 5
            if (result[25:22] >= 5)
                result[25:22] = result[25:22] + 4'd3;

            //Check if thousand digit >= 5
            if (result[29:26] >= 5)
                result[29:26] = result[29:26] + 4'd3;

            //Shift everything left
            result = result << 1;
        end

        //Decode output from result
        BCD = result[29:14];
    end
    
endmodule
