module alu #(
    parameter REG_WIDTH = 32
                )(
        input logic [REG_WIDTH-1:0] ALUop1,
        input logic [REG_WIDTH-1:0] ALUop2,
        input logic [4:0]           ALUctrl,
        output logic[REG_WIDTH-1:0] ALUout,
        output logic EQ
    );
    logic signed [63:0] signed_product;

    // Sign-extend both 32-bit operands to 64 bits before multiplication
    assign signed_product = $signed({{32{ALUop1[31]}}, ALUop1}) * $signed({{32{ALUop2[31]}}, ALUop2});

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
       5'b00000: ALUout = ALUop1 + ALUop2; //add
       5'b00001: ALUout = ALUop1 - ALUop2; //sub
       5'b00010: ALUout = ALUop1 & ALUop2; //and
       5'b00011: ALUout = ALUop1 | ALUop2; //or
       5'b00100: ALUout = ALUop1 ^ ALUop2; //xor
       5'b00101: ALUout = ALUop1 << ALUop2[4:0]; //lsl
       5'b00110: ALUout = ALUop1 >> ALUop2[4:0]; //lsr
       5'b00111: ALUout = $signed(ALUop1) >>> ALUop2[4:0]; //asr
       5'b01000: ALUout = {31'b0, $signed(ALUop1) < $signed(ALUop2)}; //slt
       5'b01001: ALUout = {31'b0, ALUop1 < ALUop2}; //sltu
       5'b01010: ALUout = signed_product[31:0];  // mul: lower 32 bits of multiplication
       5'b01011: ALUout = signed_product[63:32]; // mulh: upper 32 bits of signed multiplication
       5'b01100: ALUout = signed_product[63:32] + (ALUop2[31] ? ALUop1 : 32'b0); // mulhsu: upper 32 bits of signed × unsigned multiplication
       5'b01101: ALUout = signed_product[63:32] + (ALUop1[31] ? ALUop2 : 32'b0) + (ALUop2[31] ? ALUop1 : 32'b0); // mulhu: upper 32 bits of unsigned multiplication
       5'b01110: begin // div: signed division
        if (ALUop2 == 32'b0)
            ALUout = 32'hFFFFFFFF; // Division by zero returns -1
        else if (ALUop1 == 32'h80000000 && ALUop2 == 32'hFFFFFFFF)
            ALUout = 32'h80000000; // Signed overflow: MIN_INT / -1
        else
            ALUout = $signed(ALUop1) / $signed(ALUop2); // Signed quotient
       end
       5'b01111: begin // divu: unsigned division
        if (ALUop2 == 32'b0)
            ALUout = 32'hFFFFFFFF; // Division by zero returns all 1s
        else
            ALUout = ALUop1 / ALUop2; // Unsigned quotient
       end
       5'b10000: begin // rem: signed remainder
        if (ALUop2 == 32'b0)
            ALUout = ALUop1; // Division by zero returns the dividend
        else if (ALUop1 == 32'h80000000 && ALUop2 == 32'hFFFFFFFF)
            ALUout = 32'b0; // Signed overflow: MIN_INT % -1 = 0
        else
            ALUout = $signed(ALUop1) % $signed(ALUop2); // Signed remainder
       end
       5'b10001: begin // remu: unsigned remainder
        if (ALUop2 == 32'b0)
            ALUout = ALUop1; // Division by zero returns the dividend
        else
            ALUout = ALUop1 % ALUop2; // Unsigned remainder
       end
        5'b10010: ALUout = Dot4; //mac4
       default: begin
            ALUout = 32'b0;
       end
       endcase
    EQ = (ALUout == 32'b0);
    end
        

endmodule
