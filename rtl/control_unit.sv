module control_unit (
    input  logic [6:0] op,          // opcode [6:0]
    input  logic [2:0] funct3,      // [14:12]
    input  logic [6:0] funct7,      // Full 7-bit funct7 field [31:25], used to identify R-type instructions including the M extension
    output logic [1:0] ResultSrc,   // Which value is written into register
    output logic       MemWrite,    // data memory write enable
    output logic [4:0] ALUControl,  // ALU operations
    output logic       ALUSrcA,     // ALU first operand: 0 = rs1, 1 = PC (auipc)
    output logic       ALUSrcB,     // ALU second operand: 0 = rs2, 1 = immediate
    output logic [2:0] ImmSrc,      // sign extend type
    output logic       RegWrite,    // register write enable
    output logic       Branch,      // all branches 
    output logic       Jump,        // jal, jalr
    output logic       Jalr         // jalr only
);

    logic [1:0] ALUOp;   // decoder to ALU decoder

always_comb begin
    // default values
    RegWrite  = 1'b0;
    ImmSrc    = 3'b000;
    ALUSrcA   = 1'b0;
    ALUSrcB   = 1'b0;
    MemWrite  = 1'b0;
    ResultSrc = 2'b00;
    Branch    = 1'b0;
    Jump      = 1'b0;
    ALUOp     = 2'b00;

    case (op)
        //loading instructions (lb, lh, lw, lbu, lhu)
        7'b0000011: begin
            RegWrite  = 1'b1;
            ALUSrcB   = 1'b1;
            ResultSrc = 2'b01;
        end
        //storing instructions (sb, sh, sw)
        7'b0100011: begin
            ImmSrc    = 3'b001;
            ALUSrcB   = 1'b1;
            MemWrite  = 1'b1;
        end
        //Register ALU instructions
        7'b0110011: begin
            RegWrite  = 1'b1;
            ALUOp     = 2'b10;
        end
        //Immediate ALU Instructions
        7'b0010011: begin
            RegWrite  = 1'b1;
            ALUSrcB   = 1'b1;
            ALUOp     = 2'b10;
        end
        //Branch Instructions (beq, bne, blt, bge, bltu, bgeu)
        7'b1100011: begin
            ImmSrc    = 3'b010;
            Branch    = 1'b1;
            ALUOp     = 2'b01;
        end
        //Jump and link instruction (jal)
        7'b1101111: begin
            RegWrite  = 1'b1;
            ImmSrc    = 3'b011;
            ResultSrc = 2'b10;
            Jump      = 1'b1;
        end
        //Jump and link register instruction (jalr)
        7'b1100111: begin
            RegWrite  = 1'b1;
            ALUSrcB   = 1'b1;
            ResultSrc = 2'b10;
            Jump      = 1'b1;
        end
        //loading upper immediate instruction (lui)
        7'b0110111: begin
            RegWrite  = 1'b1;
            ImmSrc    = 3'b100;
            ResultSrc = 2'b11;
        end
        //add upper immediate to PC (auipc): rd = PC + (imm << 12)
        7'b0010111: begin
            RegWrite  = 1'b1;       // save the result in rd
            ImmSrc    = 3'b100;     // U-type immediate, same as lui
            ALUSrcA   = 1'b1;       // ALU first input = PC
            ALUSrcB   = 1'b1;       // ALU second input = immediate
            ResultSrc = 2'b00;      // write the ALU result
        end

        //mac4, our own instruction for the TinyML layers
        7'b0001011: begin
            RegWrite  = 1'b1;
            ALUOp     = 2'b11;
        end

        //default case for unknown OP
        default:    RegWrite = 1'b0;
    endcase
end

// ALU decoder
// ALUOp comes from the main decoder and identifies the instruction category
// For arithmetic instructions, funct3 and funct7 determine the ALU operation
always_comb
    case (ALUOp)
        2'b00:   ALUControl = 5'b00000;          // add: load/store address, jalr target, auipc PC + imm
        2'b01:                                  // branches compare rs1 and rs2
            case (funct3)
                3'b100, 3'b101: ALUControl = 5'b01000;   // blt, bge use slt
                3'b110, 3'b111: ALUControl = 5'b01001;   // bltu, bgeu use sltu
                default:        ALUControl = 5'b00001;   // beq, bne use sub
            endcase
        2'b10: begin                               // R-type and I-type, need check funct3 for operation
                // M-extension instructions
                if (op == 7'b0110011 && funct7 == 7'b0000001) begin
                    case (funct3)
                        3'b000: ALUControl = 5'b01010; // mul
                        3'b001: ALUControl = 5'b01011; // mulh
                        3'b010: ALUControl = 5'b01100; // mulhsu
                        3'b011: ALUControl = 5'b01101; // mulhu
                        3'b100: ALUControl = 5'b01110; // div
                        3'b101: ALUControl = 5'b01111; // divu
                        3'b110: ALUControl = 5'b10000; // rem
                        3'b111: ALUControl = 5'b10001; // remu
                        default: ALUControl = 5'b00000;
                    endcase
                end
                else begin
                    // R type and I type instructions
            case (funct3)
                3'b000:  if (op[5] == 1'b1 && funct7[5] == 1'b1)
                             ALUControl = 5'b00001;    // sub, op[5] only 1 for R-type so addi with negative imm dont become sub
                         else
                             ALUControl = 5'b00000;    // add or addi
                3'b001:  ALUControl = 5'b00101;        // shift left logical, sll or slli
                3'b010:  ALUControl = 5'b01000;        // set less than (signed), slt or slti
                3'b011:  ALUControl = 5'b01001;        // set less than unsigned, sltu or sltiu
                3'b100:  ALUControl = 5'b00100;        // xor or xori
                3'b101:  if (funct7[5] == 1'b1)
                             ALUControl = 5'b00111;    // shift right arithmetic, keep sign bit, sra or srai
                         else
                             ALUControl = 5'b00110;    // shift right logical, fill zero, srl or srli
                3'b110:  ALUControl = 5'b00011;        // or or ori
                3'b111:  ALUControl = 5'b00010;        // and or andi
                default: ALUControl = 5'b00000;        // funct3 not used so just add
            endcase
                end
        end
        2'b11:   ALUControl = 5'b10010;          // mac4
        default: ALUControl = 5'b00000;              // ALUOp not used so just add
    endcase


//jalr flag used in execute stage to select (rs1 + imm) as next PC value
assign Jalr = (op == 7'b1100111);

endmodule
