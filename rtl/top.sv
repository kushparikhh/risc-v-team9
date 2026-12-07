/* verilator lint_off UNUSED */
//Pipelined top level
module top #(
    parameter DATA_WIDTH = 32,
    parameter DATA_MEM_ADDRESS_WIDTH = 17, // 127KB for simulation
    parameter IMEM_FILE = "program.hex" //instruction memory contents
)(
    input logic clk,
    input logic rst,
    input logic trigger, 
    output logic [DATA_WIDTH-1:0] a0,

    //Memory-Mapped IO ports - Loads/Stores addressed from  0xFFFF0000 to 0xFFFFFFFF go to peripherals, not data memory
    output logic [DATA_WIDTH-1:0] MMIO_addr, //Access address
    output logic [DATA_WIDTH-1:0] MMIO_wdata, //Data being stored
    output logic MMIO_we, //Write Enable, therefore store to an MMIO register this cycle
    output logic MMIO_re, //Read Enable, therefore load from an MMIO register this cycle
    input logic [DATA_WIDTH-1:0] MMIO_rdata //Data returned by peripheral
);

    //Fetch wires
    logic [DATA_WIDTH-1:0] PCF, PCPlus4F, InstrF;

    //Decode wires
    logic [DATA_WIDTH-1:0] PCD, PCPlus4D, InstrD, RD1D, RD2D, ImmExtD;
    logic [4:0] Rs1D, Rs2D, RdD;
    logic [2:0] ImmSrcD, funct3D;
    logic ALUSrcAD, ALUSrcBD, RegWriteD, MemWriteD, JumpD, BranchD, JalrD;
    logic [1:0] ResultSrcD;
    logic [3:0] ALUControlD;

    //Execute wires
    logic [DATA_WIDTH-1:0] PCE, PCPlus4E, ImmExtE, RD1E, RD2E;
    logic [DATA_WIDTH-1:0] SrcAE, SrcBE, ALUResultE, WriteDataE, PCTargetE;
    logic [4:0] Rs1E, Rs2E, RdE;
    logic [2:0] funct3E;
    logic ZeroE, BranchTakenE;
    logic ALUSrcAE, ALUSrcBE, RegWriteE, MemWriteE, JumpE, BranchE, JalrE;
    logic [1:0] ResultSrcE, PCSrcE;
    logic [3:0] ALUControlE;
    logic [1:0] ForwardAE, ForwardBE;
    logic [DATA_WIDTH-1:0] ForwardRD1E, ForwardRD2E, ForwardDataM;

    //Memory wires
    logic [DATA_WIDTH-1:0] PCPlus4M, ImmExtM, ALUResultM, ReadDataM, WriteDataM;
    logic [4:0] RdM;
    logic [2:0] funct3M;
    logic RegWriteM, MemWriteM;
    logic [1:0] ResultSrcM;
    logic [DATA_WIDTH-1:0] DataMemRDM; //Data memory output before the MMIO select
    logic IsMMIOM;

    //Writeback wires
    logic [DATA_WIDTH-1:0] PCPlus4W, ImmExtW, ALUResultW, ReadDataW, ResultW;
    logic [4:0] RdW;
    logic RegWriteW;
    logic [1:0] ResultSrcW;
    
    //Hazard signals in preparation for hazard unit module
    logic StallF, StallD, FlushD, FlushE;
    
    /* FETCH STAGE */

    //PC block: HOLDS PCf and picks the next one (+4, branch/jal, jalr)
    pc_top pc_inst (
        .clk(clk),
        .rst(rst),
        .en(~StallF),
        .PCSrcE(PCSrcE),
        .PCTargetE(PCTargetE),
        .ALUResultE(ALUResultE),
        .PCF(PCF),
        .PCPlus4F(PCPlus4F)
    );

    imem #(
        .MEM_FILE(IMEM_FILE)
    )imem_inst (
        .pc(PCF),
        .instr(InstrF)
    );

    //Update IF/ID pipeline register
    if_id_reg if_id_inst (
        .clk(clk),
        .rst(rst),
        .en(~StallD),
        .flush(FlushD),
        .InstrF(InstrF),
        .PCF(PCF),
        .PCPlus4F(PCPlus4F),
        .InstrD(InstrD),
        .PCD(PCD),
        .PCPlus4D(PCPlus4D)
    );

    /* DECODE STAGE */

    //instruction fields labelled  for debugging and reuse in hazard unit
    assign Rs1D = InstrD[19:15];
    assign Rs2D = InstrD[24:20];
    assign RdD = InstrD[11:7];
    assign funct3D = InstrD[14:12];

    //control unit
    control_unit control_inst (
        .op(InstrD[6:0]),
        .funct3(funct3D),
        .funct7b5(InstrD[30]),
        .ResultSrc(ResultSrcD),
        .MemWrite(MemWriteD),
        .ALUControl(ALUControlD),
        .ALUSrcA(ALUSrcAD),
        .ALUSrcB(ALUSrcBD),
        .ImmSrc(ImmSrcD),
        .RegWrite(RegWriteD),
        .Branch(BranchD),
        .Jump(JumpD),
        .Jalr(JalrD)
    );

    //sign extend
    extend extend_inst (
        .instr(InstrD),
        .imm_src(ImmSrcD),
        .imm_ext(ImmExtD)
    );

    //register file: read in Decode, written by Writeback (on falling edge)
    reg_file reg_file_inst (
        .clk(clk),
        .A1(Rs1D),
        .A2(Rs2D),
        .A3(RdW),
        .WD3(ResultW),
        .WE3(RegWriteW),
        .RD1(RD1D),
        .RD2(RD2D),
        .a0(a0)
    );

    //Update ID/EX pipeline register
    id_ex_reg id_ex_inst (
        .clk(clk),
        .rst(rst),
        .flush(FlushE),
        .RegWriteD(RegWriteD),
        .ResultSrcD(ResultSrcD),
        .MemWriteD(MemWriteD),
        .ALUControlD(ALUControlD),
        .ALUSrc1D(ALUSrcAD),
        .ALUSrc2D(ALUSrcBD),
        .JumpD(JumpD),
        .BranchD(BranchD),
        .JalrD(JalrD),
        .RegWriteE(RegWriteE),
        .ResultSrcE(ResultSrcE),
        .MemWriteE(MemWriteE),
        .ALUControlE(ALUControlE),
        .ALUSrc1E(ALUSrcAE),
        .ALUSrc2E(ALUSrcBE),
        .JumpE(JumpE),
        .BranchE(BranchE),
        .JalrE(JalrE),
        .RD1D(RD1D),
        .RD2D(RD2D),
        .PCD(PCD),
        .ImmExtD(ImmExtD),
        .PCPlus4D(PCPlus4D),
        .funct3D(funct3D),
        .Rs1D(Rs1D),
        .Rs2D(Rs2D),
        .RdD(RdD),
        .RD1E(RD1E),
        .RD2E(RD2E),
        .PCE(PCE),
        .ImmExtE(ImmExtE),
        .PCPlus4E(PCPlus4E),
        .funct3E(funct3E),
        .Rs1E(Rs1E),
        .Rs2E(Rs2E),
        .RdE(RdE)
    );

    /* EXECUTE STAGE */

    //Forwarding muxes. Used to pick newest value of rs1/rs2
    always_comb begin
        case (ForwardAE)
            2'b01: ForwardRD1E = ResultW;
            2'b10: ForwardRD1E = ForwardDataM;
            default: ForwardRD1E = RD1E;
        endcase

        case (ForwardBE)
            2'b01: ForwardRD2E = ResultW;
            2'b10: ForwardRD2E = ForwardDataM;
            default: ForwardRD2E = RD2E;
        endcase
    end

    //ALU source muxes are updated to use forwarded values
    assign SrcAE = ALUSrcAE ? PCE : ForwardRD1E ;  //PC for auipc, otherwise rs1
    mux srcb_mux (
        .in0(ForwardRD2E),
        .in1(ImmExtE),
        .sel(ALUSrcBE),
        .out(SrcBE)
    );

    //ALU
    alu alu_inst (
        .ALUop1(SrcAE), 
        .ALUop2(SrcBE), 
        .ALUctrl(ALUControlE),
        .ALUout(ALUResultE), 
        .EQ(ZeroE)
    );

    //Read data 2 is stored and used as the forwarded rs2 value
    assign WriteDataE = ForwardRD2E;

    //Branch/jal target
    assign PCTargetE = PCE + ImmExtE;

    //branch decision 
    always_comb begin
        case (funct3E)
            3'b000: BranchTakenE = ZeroE; //beq
            3'b001: BranchTakenE = ~ZeroE; //bne
            3'b100: BranchTakenE = ~ZeroE; //blt when slt is 1
            3'b101: BranchTakenE = ZeroE; //bge when slt is 0
            3'b110: BranchTakenE = ~ZeroE; //bltu when sltu is 1
            3'b111: BranchTakenE = ZeroE; //bgeu when sltu is 0
            default: BranchTakenE = 1'b0;
        endcase

        if (JalrE) PCSrcE = 2'b10; //jalr: rs1 + imm
        else if (JumpE || (BranchE && BranchTakenE)) PCSrcE = 2'b01; //jal or taken branch: PC + imm
        else PCSrcE = 2'b00; //PC + 4
    end

    //Update EX/MEM pipeline register
    ex_mem_reg ex_mem_inst (
        .clk(clk),
        .rst(rst),
        .RegWriteE(RegWriteE),
        .ResultSrcE(ResultSrcE),
        .MemWriteE(MemWriteE),
        .RegWriteM(RegWriteM),
        .ResultSrcM(ResultSrcM),
        .MemWriteM(MemWriteM),
        .ALUResultE(ALUResultE),
        .WriteDataE(WriteDataE),
        .PCPlus4E(PCPlus4E),
        .ImmExtE(ImmExtE),
        .funct3E(funct3E),
        .RdE(RdE),
        .ALUResultM(ALUResultM),
        .WriteDataM(WriteDataM),
        .PCPlus4M(PCPlus4M),
        .ImmExtM(ImmExtM),
        .funct3M(funct3M),
        .RdM(RdM)
    );

    /* MEMORY STAGE */

    //Data Memory
    data_mem #(
    .ADDRESS_WIDTH(DATA_MEM_ADDRESS_WIDTH)
    ) data_mem_inst (
        .clk(clk),
        .WE(MemWriteM & ~IsMMIOM), //Prevents wreiting to data memory for MMIO store instructions
        .funct3(funct3M),
        .A(ALUResultM),
        .WD(WriteDataM),
        .RD(DataMemRDM)
    );

    //Memory-mapped I/O space is the top 64 KB of the address space (0xFFFF0000-0xFFFFFFFF)
    assign IsMMIOM = (ALUResultM[31:16] == 16'hFFFF);
    assign MMIO_addr = ALUResultM;
    assign MMIO_wdata = WriteDataM;
    assign MMIO_we = MemWriteM & IsMMIOM;
    assign MMIO_re = (ResultSrcM == 2'b01) & IsMMIOM; //Load instruction (ResultSrc = memory) to the MMIO range
    assign ReadDataM = IsMMIOM ? MMIO_rdata : DataMemRDM; //Loads read the peripheral instead of memory

    //Selects value to forward from Memory, therefore what this instruction will actually write
    always_comb begin
        case (ResultSrcM)
            2'b10: ForwardDataM = PCPlus4M; //jal, jalr
            2'b11: ForwardDataM = ImmExtM; //lui
            default: ForwardDataM = ALUResultM; //ALU ops, auipc
        endcase
    end

    //MEM/WB pipeline register
    mem_wb_reg mem_wb_inst (
        .clk(clk),
        .rst(rst),
        .RegWriteM(RegWriteM),
        .ResultSrcM(ResultSrcM),
        .RegWriteW(RegWriteW),
        .ResultSrcW(ResultSrcW),
        .ALUResultM(ALUResultM),
        .ReadDataM(ReadDataM),
        .PCPlus4M(PCPlus4M),
        .ImmExtM(ImmExtM),
        .RdM(RdM),
        .ALUResultW(ALUResultW),
        .ReadDataW(ReadDataW),
        .PCPlus4W(PCPlus4W),
        .ImmExtW(ImmExtW),
        .RdW(RdW)
    );

    /* WRITEBACK STAGE */
    //result mux: ALU (00), memory (01), PC+4 (10), immediate for lui (11)
    always_comb begin
        case (ResultSrcW)
            2'b01: ResultW = ReadDataW;
            2'b10: ResultW = PCPlus4W;
            2'b11: ResultW = ImmExtW;
            default: ResultW = ALUResultW;
        endcase
    end

    //Hazard unit. Able to handle forwarding, load-use stall and branch/fump flush
    hazard_unit hazard_inst (
        .Rs1E(Rs1E),
        .Rs2E(Rs2E),
        .RdM(RdM),
        .RdW(RdW),
        .RegWriteM(RegWriteM),
        .RegWriteW(RegWriteW),
        .Rs1D(Rs1D),
        .Rs2D(Rs2D),
        .RdE(RdE),
        .ResultSrcE(ResultSrcE),
        .PCSrcE(PCSrcE),
        .ForwardAE(ForwardAE),
        .ForwardBE(ForwardBE),
        .StallF(StallF),
        .StallD(StallD),
        .FlushD(FlushD),
        .FlushE(FlushE)
    );

endmodule
