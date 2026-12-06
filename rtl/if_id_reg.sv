// IF/ID pipeline register. Carries the fetched instruction into decode stage
module if_id_reg #(
    parameter DATA_WIDTH = 32
)(
    input logic clk,
    input logic rst,
    input logic en, //~StallD in top.sv, when equal to 0 register holds it's current values (stalls)
    input logic flush, //FlushD in top.sv, when equal to one it turns this stage into a NOP (No Operation)
    input logic [DATA_WIDTH-1:0] PCF,
    input logic [DATA_WIDTH-1:0] PCPlus4F,
    input logic [DATA_WIDTH-1:0] InstrF,
    input logic PredTakenF,
    output logic [DATA_WIDTH-1:0] PCD,
    output logic [DATA_WIDTH-1:0] PCPlus4D,
    output logic [DATA_WIDTH-1:0] InstrD,
    output logic PredTakenD
);

    always_ff @(posedge clk, posedge rst) begin
        if (rst || flush) begin //If reset or flush then set everything to 0
            PCD <= 0;
            PCPlus4D <= 0;
            InstrD <= 0;
            PredTakenD <= 0;
        end
        else if (en) begin //If en pass values through, else stall register
            PCD <= PCF;
            PCPlus4D <= PCPlus4F;
            InstrD <= InstrF;
            PredTakenD <= PredTakenF;
        end
    end

endmodule
