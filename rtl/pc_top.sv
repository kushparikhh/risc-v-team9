//PC top block updated to be the Fetch Stage in pipeline
//Hold PCF and selects next PC value
module pc_top #(
    parameter DATA_WIDTH = 32,
    parameter RESET_PC   = 32'hBFC00000 //Start of instruction memory
    )(
    input logic clk,
    input logic rst,
    input logic en, //~StallF from hazard unit
    input logic [1:0] PCSrcE, //branch decision from execure stage
    input logic [DATA_WIDTH-1:0] PCTargetE, //PCE + ImmExtE
    input logic [DATA_WIDTH-1:0] ALUResultE, //rs1 + imm, jalr target
    input logic [DATA_WIDTH-1:0] PCPlus4E,
    input logic PredictTakenF,
    input logic [DATA_WIDTH-1:0] PredictTargetF,
    output logic [DATA_WIDTH-1:0] PCF, //To instruction memory
    output logic [DATA_WIDTH-1:0] PCPlus4F  //To IF/ID register
);
    logic [DATA_WIDTH-1:0] PCNextF;
    
    //Adders
    assign PCPlus4F = PCF + 4;
    

    //4 to 1 mux to assign next PC value
    always_comb begin
        case  (PCSrcE)
            2'b00: PCNextF = PredictTakenF ? PredictTargetF : PCPlus4F; //follow the predictor
            2'b01: PCNextF = PCTargetE;
            2'b10: PCNextF = ALUResultE & ~32'd1; //jalr instruction, therefore clear bit 0
            2'b11: PCNextF = PCPlus4E; //predicted taken but not taken
            default: PCNextF = PCPlus4F;
        endcase
    end

    //PC register
    pc_reg #(
        .DATA_WIDTH(DATA_WIDTH),
        .RESET_PC(RESET_PC)
    ) pc_register(
        .clk(clk),
        .rst(rst),
        .en(en),
        .pc_next(PCNextF),
        .pc(PCF)
    );

endmodule
