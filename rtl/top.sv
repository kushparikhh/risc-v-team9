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
    logic [DATA_WIDTH-1:0]  PC, PCPlus4;
    logic [DATA_WIDTH-1:0]  Instr;
    logic [DATA_WIDTH-1:0]  RD1, RD2, ImmExt;
    logic [DATA_WIDTH-1:0]  SrcA, SrcB, ALUResult;
    logic                   Zero;
    logic [DATA_WIDTH-1:0]  WriteData, ReadData, Result;
    logic [1:0]             PCSrc;
    logic                   ALUSrcA, ALUSrcB, MemWrite, RegWrite;
    logic [1:0]             ResultSrc;
    logic [2:0]             ImmSrc;
    logic [4:0]             ALUControl;

     //PC block: holds the PC and picks the next one (+4, branch/jal, jalr)
     pc_top pc_inst (
        .clk(clk),
        .rst(rst),
        .PCSrc(PCSrc),
        .ImmExt(ImmExt),
        .ALUResult(ALUResult),
        .PC(PC),
        .PCPlus4(PCPlus4)
     );

       imem imem_inst (
        .pc(PC),
        .instr(Instr)
    );

        //control unit
         control_unit control_inst (
        .op(Instr[6:0]),
        .funct3(Instr[14:12]),
        .funct7(Instr[31:25]),
        .Zero(Zero),
        .PCSrc(PCSrc), 
        .ResultSrc(ResultSrc),
        .MemWrite(MemWrite),
        .ALUControl(ALUControl),
        .ALUSrcA(ALUSrcA),
        .ALUSrcB(ALUSrcB),
        .ImmSrc(ImmSrc),
        .RegWrite(RegWrite)
    );


    //sign extend
    extend extend_inst (
        .instr(Instr),
        .imm_src(ImmSrc),
        .imm_ext(ImmExt)
    );

    //back half - execute, memory, writeback

    //ALU source muxes: SrcA = rs1 or PC. SrcB = rs2 or immediate
    assign SrcA = ALUSrcA ? PC : RD1 ;  //PC for auipc, otherwise rs1
    mux srcb_mux (
        .in0(RD2),
        .in1(ImmExt),
        .sel(ALUSrcB),
        .out(SrcB)
    );

      //ALU
    alu alu_inst (
        .ALUop1(SrcA), .ALUop2(SrcB), .ALUctrl(ALUControl),
        .ALUout(ALUResult), .EQ(Zero)
    );

    //data memory
    assign WriteData = RD2;
    data_mem data_mem_inst (
        .clk(clk),
        .WE(MemWrite), 
        .funct3(Instr[14:12]),
        .A(ALUResult), 
        .WD(WriteData),
        .RD(ReadData)
    );

    //result mux: ALU (00), memory (01), PC+4 (10), immediate for lui (11)
    always_comb begin
        case (ResultSrc)
            2'b01:      Result = ReadData;
            2'b10:      Result = PCPlus4;
            2'b11:      Result = ImmExt;
            default:    Result = ALUResult;
        endcase
    end

    reg_file reg_file_inst (
        .clk(clk),
        .A1(Instr[19:15]), .A2(Instr[24:20]), .A3(Instr[11:7]),
        .WD3(Result), .WE3(RegWrite),
        .RD1(RD1), .RD2(RD2), .a0(a0)
    );

endmodule
