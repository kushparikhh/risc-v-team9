/* verilator lint_off UNUSED */
//Pipelined top level
module top #(
    parameter DATA_WIDTH = 32
) (
    input logic clk,
    input logic rst,
    input logic trigger, 
    output logic [DATA_WIDTH-1:0] a0
);

    //Fetch wires
    logic [DATA_WIDTH-1:0] PCF, PCPlus4F, InstrF, PredictTargetF;
    logic PredictTakenF;

    //Decode wires
    logic [DATA_WIDTH-1:0] PCD, PCPlus4D, InstrD, RD1D, RD2D, ImmExtD;
    logic [4:0] Rs1D, Rs2D, RdD;
    logic [2:0] ImmSrcD, funct3D;
    logic ALUSrcAD, ALUSrcBD, RegWriteD, MemWriteD, JumpD, BranchD, JalrD;
    logic [1:0] ResultSrcD;
    logic [4:0] ALUControlD;
    logic PredTakenD;

    //Execute wires
    logic [DATA_WIDTH-1:0] PCE, PCPlus4E, ImmExtE, RD1E, RD2E;
    logic [DATA_WIDTH-1:0] SrcAE, SrcBE, ALUResultE, WriteDataE, PCTargetE;
    logic [4:0] Rs1E, Rs2E, RdE;
    logic [2:0] funct3E;
    logic ZeroE, BranchTakenE, PredTakenE;
    logic ALUSrcAE, ALUSrcBE, RegWriteE, MemWriteE, JumpE, BranchE, JalrE;
    logic [1:0] ResultSrcE, PCSrcE;
    logic [4:0] ALUControlE;
    logic [1:0] ForwardAE, ForwardBE;
    logic [DATA_WIDTH-1:0] ForwardRD1E, ForwardRD2E, ForwardDataM;

    //Memory wires
    logic [DATA_WIDTH-1:0] PCPlus4M, ImmExtM, ALUResultM, ReadDataM, WriteDataM;
    logic [4:0] RdM;
    logic [2:0] funct3M;
    logic RegWriteM, MemWriteM;
    logic [1:0] ResultSrcM;

    //Writeback wires
    logic [DATA_WIDTH-1:0] PCPlus4W, ImmExtW, ALUResultW, ReadDataW, ResultW;
    logic [4:0] RdW;
    logic RegWriteW;
    logic [1:0] ResultSrcW;
    
    //Hazard signals in preparation for hazard unit module
    //(Cache also inlcluded)
    logic StallF, StallD, StallE, StallM, StallW, FlushD, FlushE;

    //Data cache signals
    logic MemReadM, CacheStall, CacheReq, CacheReady;
    logic [DATA_WIDTH-1:0] MemA, MemWD, MemRD;
    logic MemWE;
    logic [2:0] MemFunct3;

    // L1 to L2 cache signals
    logic L2Req, L2Ready, L2WE;
    logic [31:0] L2A, L2WD, L2RD;
    logic [2:0] L2Funct3;
    

    //Instruction cache signals
    logic ICacheReady, ICacheStall;
    logic [DATA_WIDTH-1:0] IMemA, IMemRD;

    /* FETCH STAGE */

    //PC block: HOLDS PCf and picks the next one (+4, branch/jal, jalr)
    pc_top pc_inst (
        .clk(clk),
        .rst(rst),
        .en(~StallF),
        .PCSrcE(PCSrcE),
        .PCTargetE(PCTargetE),
        .ALUResultE(ALUResultE),
        .PCPlus4E(PCPlus4E),
        .PredictTakenF(PredictTakenF),
        .PredictTargetF(PredictTargetF),
        .PCF(PCF),
        .PCPlus4F(PCPlus4F)
    );

        //Instruction cache, imem is only read through it on a miss
    icache icache_inst (
        .clk(clk),
        .rst(rst),
        .pc(PCF),
        .instr(InstrF),
        .ready(ICacheReady),
        .memory_address(IMemA),
        .memory_read_data(IMemRD)
    );

    imem imem_inst (
        .pc(IMemA),
        .instr(IMemRD)
    );

    assign ICacheStall = ~ICacheReady;

    //2-bit branch predictor + BTB: guesses in Fetch, learns in Execute
    branch_predictor bp_inst (
        .clk(clk),
        .rst(rst),
        .pc_f(PCF),
        .predict_taken(PredictTakenF),
        .predict_target(PredictTargetF),
        .update_en(BranchE & ~StallE),
        .pc_e(PCE),
        .taken_e(BranchTakenE),
        .target_e(PCTargetE)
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
        .PredTakenF(PredictTakenF),
        .InstrD(InstrD),
        .PCD(PCD),
        .PCPlus4D(PCPlus4D),
        .PredTakenD(PredTakenD)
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
        .funct7(InstrD[31:25]),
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
        .en(~StallE),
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
        .PredTakenD(PredTakenD),
        .RegWriteE(RegWriteE),
        .ResultSrcE(ResultSrcE),
        .MemWriteE(MemWriteE),
        .ALUControlE(ALUControlE),
        .ALUSrc1E(ALUSrcAE),
        .ALUSrc2E(ALUSrcBE),
        .JumpE(JumpE),
        .BranchE(BranchE),
        .JalrE(JalrE),
        .PredTakenE(PredTakenE),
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
        else if (JumpE) PCSrcE = 2'b01; //jal: PC + imm
        else if (BranchE && BranchTakenE && !PredTakenE) PCSrcE = 2'b01; //taken but predicted not taken
        else if (BranchE && !BranchTakenE && PredTakenE) PCSrcE = 2'b11; //predicted taken but not taken
        else PCSrcE = 2'b00; //prediction correct, or not a branch
    end

    //Update EX/MEM pipeline register
    ex_mem_reg ex_mem_inst (
        .clk(clk),
        .rst(rst),
        .en(~StallM),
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

    //Check if the instruction in Memory is a load
    assign MemReadM = (ResultSrcM == 2'b01);

    //Send a request for any load or store and stall until ready
    assign CacheReq   = MemReadM | MemWriteM;
    assign CacheStall = CacheReq & ~CacheReady;

    data_cache data_cache_inst (
        .clk(clk),
    .rst(rst),

    // CPU side
    .req(CacheReq),
    .write_enable(MemWriteM),
    .address(ALUResultM),
    .funct3(funct3M),
    .write_data(WriteDataM),
    .read_data(ReadDataM),
    .ready(CacheReady),

    // L2 side
    .memory_req(L2Req),
    .memory_ready(L2Ready),
    .memory_address(L2A),
    .memory_write_enable(L2WE),
    .memory_write_data(L2WD),
    .memory_funct3(L2Funct3),
    .memory_read_data(L2RD)
);

    l2_cache l2_cache_inst (
        .clk(clk),
        .rst(rst),

        // L1 side
        .req(L2Req),
        .write_enable(L2WE),
        .address(L2A),
        .funct3(L2Funct3),
        .write_data(L2WD),
        .read_data(L2RD),
        .ready(L2Ready),

        // Main memory side
        .memory_address(MemA),
        .memory_write_enable(MemWE),
        .memory_write_data(MemWD),
        .memory_funct3(MemFunct3),
        .memory_read_data(MemRD)
    );

    //Data memory is accessed through the cache
    data_mem data_mem_inst (
        .clk(clk),
        .WE(MemWE),
        .funct3(MemFunct3),
        .A(MemA),
        .WD(MemWD),
        .RD(MemRD)
    );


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
        .en(~StallW),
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
        .CacheStall(CacheStall | ICacheStall),
        .ForwardAE(ForwardAE),
        .ForwardBE(ForwardBE),
        .StallF(StallF),
        .StallD(StallD),
        .StallE(StallE),
        .StallM(StallM),
        .StallW(StallW),
        .FlushD(FlushD),
        .FlushE(FlushE)
    );

endmodule
