// ID/EX pipeline register. Carries the decoded instruction into execute stage
module id_ex_reg #(
    parameter DATA_WIDTH = 32
)(
    input logic clk,
    input logic rst,
    input logic en,  //StallE in top.sv, when equal to 0 register holds its current values (stalls)
    input logic flush, //FlushE in top.sv, when equal to one it turns this stage into a NOP (No Operation)

    //Control Signals
    input logic RegWriteD,
    input logic [1:0] ResultSrcD,
    input logic MemWriteD,
    input logic [3:0] ALUControlD,
    input logic ALUSrc1D,
    input logic ALUSrc2D,
    input logic JumpD,
    input logic BranchD,
    input logic JalrD,
    input logic PredTakenD,
    output logic RegWriteE,
    output logic [1:0] ResultSrcE,
    output logic MemWriteE,
    output logic [3:0] ALUControlE,
    output logic ALUSrc1E,
    output logic ALUSrc2E,
    output logic JumpE,
    output logic BranchE,
    output logic JalrE,
    output logic PredTakenE,

    //Data Signals
    input logic [DATA_WIDTH-1:0] RD1D, //Read data 1 in decode stage
    input logic [DATA_WIDTH-1:0] RD2D, //Read data 2 inc decode stage
    input logic [DATA_WIDTH-1:0] PCD,
    input logic [DATA_WIDTH-1:0] ImmExtD,
    input logic [DATA_WIDTH-1:0] PCPlus4D,
    input logic [2:0] funct3D, //Branch type + load/store size
    input logic [4:0] Rs1D,
    input logic [4:0] Rs2D,
    input logic [4:0] RdD,

    output logic [DATA_WIDTH-1:0] RD1E, //Read data 1 in execute stage
    output logic [DATA_WIDTH-1:0] RD2E, //Read data 2 in execute stage
    output logic [DATA_WIDTH-1:0] PCE,
    output logic [DATA_WIDTH-1:0] ImmExtE,
    output logic [DATA_WIDTH-1:0] PCPlus4E,
    output logic [2:0] funct3E,
    output logic [4:0] Rs1E,
    output logic [4:0] Rs2E,
    output logic [4:0] RdE
);

    always_ff @(posedge clk, posedge rst) begin
        if (rst || flush) begin
            RegWriteE <= 0;
            ResultSrcE <= 0;
            MemWriteE <= 0;
            ALUControlE <= 0;
            ALUSrc1E <= 0;
            ALUSrc2E <= 0;
            JumpE <= 0;
            BranchE <= 0;
            JalrE <= 0;
            PredTakenE <= 0;

            RD1E <= 0;
            RD2E <= 0;
            PCE <= 0;
            ImmExtE <= 0;
            PCPlus4E <= 0;
            funct3E <= 0;
            Rs1E <= 0;
            Rs2E <= 0;
            RdE <= 0;
        end
        else if(en)begin
            //Control signals
            RegWriteE <= RegWriteD;
            ResultSrcE <= ResultSrcD;
            MemWriteE <= MemWriteD;
            ALUControlE <= ALUControlD;
            ALUSrc1E <= ALUSrc1D;
            ALUSrc2E <= ALUSrc2D;
            JumpE <= JumpD;
            BranchE <= BranchD;
            JalrE <= JalrD;
            PredTakenE <= PredTakenD;

            //Data signals
            RD1E <= RD1D;
            RD2E <= RD2D;
            PCE <= PCD;
            ImmExtE <= ImmExtD;
            PCPlus4E <= PCPlus4D;
            funct3E <= funct3D;
            Rs1E <= Rs1D;
            Rs2E <= Rs2D;
            RdE <= RdD;
        end
    end

endmodule
