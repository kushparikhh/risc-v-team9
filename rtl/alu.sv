module alu #(
    parameter REG_WIDTH = 32
                )(
        input logic [REG_WIDTH-1:0] ALUop1,
        input logic [REG_WIDTH-1:0] ALUop2,
        input logic [3:0]           ALUctrl,
        output logic[REG_WIDTH-1:0] ALUout,
        output logic EQ
    );

     // needed for tinyml
     // multiply each byte of ALUop1 with the same byte of ALUop2 and add them up
     logic signed [15:0] P0, P1, P2, P3;
     logic        [31:0] Dot4;

     assign P0 = $signed(ALUop1[7:0])   * $signed(ALUop2[7:0]);
     assign P1 = $signed(ALUop1[15:8])  * $signed(ALUop2[15:8]);
     assign P2 = $signed(ALUop1[23:16]) * $signed(ALUop2[23:16]);
     assign P3 = $signed(ALUop1[31:24]) * $signed(ALUop2[31:24]);
     assign Dot4 = {{16{P0[15]}}, P0} + {{16{P1[15]}}, P1} + {{16{P2[15]}}, P2} + {{16{P3[15]}}, P3};

    always_comb begin

        ALUout = 32'b0;

       case(ALUctrl)
       4'b0000: ALUout = ALUop1 + ALUop2; //add
       4'b0001: ALUout = ALUop1 - ALUop2; //sub
       4'b0010: ALUout = ALUop1 & ALUop2; //and
       4'b0011: ALUout = ALUop1 | ALUop2; //or
       4'b0100: ALUout = ALUop1 ^ ALUop2; //xor
       4'b0101: ALUout = ALUop1 << ALUop2[4:0]; //lsl
       4'b0110: ALUout = ALUop1 >> ALUop2[4:0]; //lsr
       4'b0111: ALUout = $signed(ALUop1) >>> ALUop2[4:0]; //asr
       4'b1000: ALUout = {31'b0, $signed(ALUop1) < $signed(ALUop2)}; //slt
       4'b1001: ALUout = {31'b0, ALUop1 < ALUop2}; //sltu
       4'b1010: ALUout = Dot4; //mac4

       default: begin
            ALUout = 32'b0;
       end
       endcase
    EQ = (ALUout == 32'b0);
    end
        

endmodule
