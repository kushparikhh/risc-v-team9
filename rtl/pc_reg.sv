module pc_reg #(
    parameter DATA_WIDTH = 32,
    parameter RESET_PC =32'hBFC00000 //Start of instruction memory
)
(
    input logic clk,
    input logic rst,
    input logic en,
    input logic [DATA_WIDTH-1:0] pc_next,
    output logic [DATA_WIDTH-1:0] pc
);

    always_ff @(posedge clk, posedge rst) begin
        if (rst) pc <= RESET_PC;
        else if (en) pc <= pc_next; //If enable == 1 then update pc, else it holds its value (stall)
    end

endmodule
