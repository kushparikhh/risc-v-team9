//PC top block. Hold PC and assigns its next value
module pc_top #(
    parameter DATA_WIDTH = 32,
    parameter RESET_PC   = 32'hBFC00000 //Start of instruction memory
    )(
    input logic clk,
    input logic rst,
    input logic [1:0] PCSrc, //From control_unit.sv
    input logic [DATA_WIDTH-1:0] ImmExt, //From extend.sv
    input logic [DATA_WIDTH-1:0] ALUResult, //rs1 + imm, jalr target
    output logic [DATA_WIDTH-1:0] PC, //To instruction memory
    output logic [DATA_WIDTH-1:0] PCPlus4  //Return address for jal and jalr
);
    logic [DATA_WIDTH-1:0] PCTarget;
    logic [DATA_WIDTH-1:0] PCNext;
    
    //Adders
    assign PCPlus4 = PC + 4;
    assign PCTarget = PC + ImmExt;
    

    //3 to 1 mux to assign next PC value
    always_comb begin
        case  (PCSrc)
            2'b00: PCNext = PCPlus4;
            2'b01: PCNext = PCTarget;
            2'b10: PCNext = ALUResult & ~32'd1; //jalr instruction, therefore clear bit 0
            default: PCNext = PCPlus4;
        endcase
    end

    //PC register
    pc_reg #(
        .DATA_WIDTH(DATA_WIDTH),
        .RESET_PC(RESET_PC)
    ) pc_register(
        .clk(clk),
        .rst(rst),
        .pc_next(PCNext),
        .pc(PC)
    );

endmodule
