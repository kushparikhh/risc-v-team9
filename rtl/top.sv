/* verilator lint_off UNUSED */
/* verilator lint_off UNDRIVEN */
module top #(
    parameter DATA_WIDTH = 32
) (
    input   logic clk,
    input   logic rst,
    input   logic trigger, 
    output  logic [DATA_WIDTH-1:0] a0    
);
    //wires
    logic [DATA_WIDTH-1:0]  PC, PCNext, PCPlus4, PCTarget;
    logic [DATA_WIDTH-1:0]  Instr;
    logic [DATA_WIDTH-1:0]  RD1, RD2, ImmExt;
    logic [DATA_WIDTH-1:0]  SrcA, SrcB, ALUResult;
    logic                   Zero;
    logic [DATA_WIDTH-1:0]  WriteData, ReadData, Result;
    logic [1:0]             PCSrc;
    logic                   ALUSrc, MemWrite, RegWrite;
    logic [1:0]             ResultSrc;
    logic [2:0]             ImmSrc;
    logic [3:0]             ALUControl;

    //front half - fetch and decode 
    assign PCPlus4  = PC + 32'd4;
    always_comb begin
        case (PCSrc)
           2'b01:      PCNext = PCTarget;
           2'b10:      PCNext = ALUResult;
           default:    PCNext = PCPlus4; 
        endcase
    end

    //placeholders
    assign PC       = 32'b0;
    assign Instr    = 32'b0;
    assign ImmExt   = 32'b0;
    

    //control unit
    control_unit control_inst (
        .op(Instr[6:0]), .funct3(Instr[14:12]), .funct7b5(Instr[30]),
        .Zero(Zero),
        .PCSrc(PCSrc), .ResultSrc(ResultSrc), .MemWrite(MemWrite),
        .ALUControl(ALUControl), .ALUSrc(ALUSrc),
        .ImmSrc(ImmSrc), .RegWrite(RegWrite)
    );

    reg_file reg_file_inst (
        .clk(clk),
        .A1(Instr[19:15]), .A2(Instr[24:20]), .A3(Instr[11:7]),
        .WD3(Result), .WE3(RegWrite),
        .RD1(RD1), .RD2(RD2), .a0(a0)
    );

    //back half placeholders 
    assign Result    = 32'b0;
    assign Zero      = 1'b0;
    assign PCTarget  = 32'b0;
    assign ALUResult = 32'b0;

endmodule
/* verilator lint_on UNDRIVEN */
/* verilator lint_on UNUSED */
