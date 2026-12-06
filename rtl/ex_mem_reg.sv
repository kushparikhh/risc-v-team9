// EX/MEM pipeline register. Carries the executed instruction into memory stage
module ex_mem_reg #(
    parameter DATA_WIDTH = 32
)(
    input logic clk,
    input logic rst,
    input logic en, //stall signal. When 0 register holds current values 

    //Control Signals
    input logic RegWriteE,
    input logic [1:0] ResultSrcE,
    input logic MemWriteE,
    output logic RegWriteM,
    output logic [1:0] ResultSrcM,
    output logic MemWriteM,

    //Data Signals
    input logic [DATA_WIDTH-1:0] ALUResultE,
    input logic [DATA_WIDTH-1:0] WriteDataE, //Holds rs2 value for stores (after forwarding)
    input logic [DATA_WIDTH-1:0] PCPlus4E, //Return address for jal/jalr
    input logic [DATA_WIDTH-1:0] ImmExtE, //Upper immediate for lui
    input logic [2:0] funct3E, //Load/store size
    input logic [4:0] RdE,

    output logic [DATA_WIDTH-1:0] ALUResultM,
    output logic [DATA_WIDTH-1:0] WriteDataM,
    output logic [DATA_WIDTH-1:0] PCPlus4M,
    output logic [DATA_WIDTH-1:0] ImmExtM,
    output logic [2:0] funct3M,
    output logic [4:0] RdM
);

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            //Control Signals
            RegWriteM <= 0;
            ResultSrcM <= 0;
            MemWriteM <= 0;

            //Data Signals
            ALUResultM <= 0;
            WriteDataM <= 0;
            PCPlus4M <= 0;
            ImmExtM <= 0;
            funct3M <= 0;
            RdM <= 0;
        end
        else if(en) begin
            //Control Signals
            RegWriteM <= RegWriteE;
            ResultSrcM <= ResultSrcE;
            MemWriteM <= MemWriteE;

            //Data Signals
            ALUResultM <= ALUResultE;
            WriteDataM <= WriteDataE;
            PCPlus4M <= PCPlus4E;
            ImmExtM <= ImmExtE;
            funct3M <= funct3E;
            RdM <= RdE;
        end
    end

endmodule
