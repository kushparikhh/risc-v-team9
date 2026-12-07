module imem #(
 parameter MEM_FILE = "program.hex" //FPGA build passes a full path
)(
    input  logic [31:0] pc,
    output logic [31:0] instr
);

logic [7:0] memory [0:4095];
logic [31:0] index;

initial begin
    $readmemh(MEM_FILE, memory);
end

assign index = pc - 32'hBFC00000;
assign instr = {memory[index + 3], memory[index + 2], memory[index + 1], memory[index]};


endmodule
