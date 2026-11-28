/* verilator lint_off UNUSED */
// Data memory with size 128 KB (0x00000 to 0x1FFFF)
// Supports word and byte addressing
module data_mem #(
    parameter ADDRESS_WIDTH = 17,
              DATA_WIDTH    = 32
)(
    input  logic                  clk,
    input  logic                  WE,       // write enable for store instructions
    input  logic [2:0]            funct3,   // 000 = byte, 010 = word, 100 = byte unsigned
    input  logic [DATA_WIDTH-1:0] A,        // address from the ALU
    input  logic [DATA_WIDTH-1:0] WD,       // data to store (
    output logic [DATA_WIDTH-1:0] RD        // data currently loaded
);

    logic [7:0] ram_array [2**ADDRESS_WIDTH-1:0];
    logic [ADDRESS_WIDTH-1:0] addr;

    assign addr = A[ADDRESS_WIDTH-1:0];

    // test data goes in at 0x10000
    initial begin
        $readmemh("data.hex", ram_array, 17'h10000);
    end

    // reading
    // word joins 4 bytes, lowest byte first (little-endian)
    always_comb begin
        case (funct3)
            3'b010:  RD = {ram_array[addr+3], ram_array[addr+2],
                           ram_array[addr+1], ram_array[addr]};   
            default: RD = {24'b0, ram_array[addr]};               
        endcase
    end

    // writing on clock edge
    always_ff @(posedge clk) begin
        if (WE) begin
            case (funct3)
                3'b010: begin                                     
                    ram_array[addr]   <= WD[7:0];
                    ram_array[addr+1] <= WD[15:8];
                    ram_array[addr+2] <= WD[23:16];
                    ram_array[addr+3] <= WD[31:24];
                end
                default: ram_array[addr] <= WD[7:0];              
            endcase
        end
    end

endmodule
