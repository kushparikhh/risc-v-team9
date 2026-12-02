/* verilator lint_off UNUSED */
module extend (
    input  logic [31:0] instr, // 32 bit risc v instruction coming from instruction memory
    input  logic [2:0]  imm_src, // selects which immediate format to extract - 000 for i-type, 001 for S-type, 010 for B-type, 011 for J-type, 100 for U-type
    output logic [31:0] imm_ext // resulting 32 bit sign extended immediate 
);


always_comb begin
    imm_ext = 32'b0;
    case (imm_src)
        3'b000: begin // I-type
            imm_ext = {{20{instr[31]}}, instr[31:20]};
        end

        3'b001: begin // S-type
            imm_ext = {{20{instr[31]}}, instr[31:25], instr[11:7]};
        end 

        3'b010: begin // B-type
            imm_ext = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};
        end

        3'b011: begin // J-type
            imm_ext = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
        end 

        3'b100: begin // U-type
            imm_ext = {instr[31:12], 12'b0};
        end

        default: imm_ext = 32'b0;
    endcase
end

endmodule
