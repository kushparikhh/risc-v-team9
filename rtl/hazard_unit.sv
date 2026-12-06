//Hazard unit

module hazard_unit (
    //Data Forwarding inputs
    input logic [4:0] Rs1E,
    input logic [4:0] Rs2E,
    input logic [4:0] RdM,
    input logic [4:0] RdW,
    input logic RegWriteM,
    input logic RegWriteW,

    //Stall inputs indicating Decode sources vs load in Execute
    input logic [4:0] Rs1D,
    input logic [4:0] Rs2D,
    input logic [4:0] RdE,
    input logic [1:0] ResultSrcE, //01 = load

    //Flush input to resolve branch/jump in Execute
    input logic [1:0] PCSrcE,

    // Stall pipeline to wait for data cache miss to resolve in Memory
    input logic CacheStall,

    //Data Forwarding outputs
    //00 = register file, 01 = Writeback, 10 = Memory
    output logic [1:0] ForwardAE,
    output logic [1:0] ForwardBE,

    //Stall outputs
    output logic StallF,
    output logic StallD,


    //New stall outputs needed for cache
    output logic StallE,
    output logic StallM,
    output logic StallW,

    //Flush outputs
    output logic FlushD,
    output logic FlushE
);
    logic lwStall;

    //Forward rs1
    always_comb begin
        if ((Rs1E != 0) && (Rs1E == RdM) && RegWriteM) ForwardAE = 2'b10; //Newest value, from Memory
        else if ((Rs1E != 0) && (Rs1E == RdW) && RegWriteW) ForwardAE = 2'b01; //From Writeback
        else ForwardAE = 2'b00; //No hazard, therefore use register file
    end

    //Forward rs2
    always_comb begin
        if ((Rs2E != 0) && (Rs2E == RdM) && RegWriteM) ForwardBE = 2'b10;
        else if ((Rs2E != 0) && (Rs2E == RdW) && RegWriteW) ForwardBE = 2'b01;
        else ForwardBE = 2'b00;
    end

    //Load-use. Stall when load in Execute writes a register the instruction in Decode needs
    //Updated for cache
    assign lwStall = (ResultSrcE == 2'b01) && (RdE != 0) && ((Rs1D == RdE) || (Rs2D == RdE));
    assign StallF = lwStall | CacheStall; //Hold PC
    assign StallD = lwStall | CacheStall; //Hold IF/ID
    assign StallE = CacheStall;  //Hold ID/EX while cache fetches a block
    assign StallM = CacheStall;  //Hold EX/MEM so the load stays in memory
    assign StallW = CacheStall;  //Hold MEM/WB so forwarding from Writeback remains valid
    assign FlushD = (PCSrcE != 2'b00) & ~CacheStall; //Taken branch/jump, therefore clear instruction in Decode
    assign FlushE = (lwStall || (PCSrcE != 2'b00)) & ~CacheStall; //NOP (no operation) into Execute on stall or taken branch/jump

       

endmodule
