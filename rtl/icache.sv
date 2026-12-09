/* verilator lint_off UNUSED */

// 1 KB 2-way set associative instruction cache, sits between the PC and imem
module icache (
    input  logic        clk,
    input  logic        rst,
    input  logic [31:0] pc,                     // PCF
    output logic [31:0] instr,                  // InstrF
    output logic        ready,                  // low while a block is being fetched
    output logic [31:0] memory_address,         // to imem
    input  logic [31:0] memory_read_data        // from imem
);

    assign Tag      = pc[31:9]; 
    assign Set      = pc[8:4];
    assign BlockOff = pc[3:2];

    logic [22:0]  Tag;
    logic [4:0]   Set;
    logic [1:0]   BlockOff;

    logic [31:0]  DataArr [1:0][31:0][3:0];     //[way][set][word]
    logic [22:0]  TagArr  [1:0][31:0];
    logic [31:0]  V0;
    logic [31:0]  V1;
    logic [31:0]  U;                            // least recently used way of each set

    logic         Hit0;
    logic         Hit1;
    logic         Hit;

    assign Hit  = Hit0 | Hit1;
    assign Hit0 = V0[Set] & (TagArr[0][Set] == Tag);
    assign Hit1 = V1[Set] & (TagArr[1][Set] == Tag);
   

    typedef enum {IDLE, FETCH} my_state;
    my_state current_state, next_state;

    logic [1:0]   count;


    always_ff @(posedge clk, posedge rst)
        if (rst)    current_state <= IDLE;
        else        current_state <= next_state;

    always_comb
        case (current_state)
            IDLE:   if (Hit==1'b0)      next_state = FETCH;
                    else                next_state = current_state;
            FETCH:  if (count==2'd3)    next_state = IDLE;
                    else                next_state = current_state;
            default: next_state = IDLE;
        endcase

    // counter
    always_ff @(posedge clk, posedge rst)
        if (rst)                        count <= 2'b0;
        else if (current_state==IDLE)   count <= 2'b0;
        else if (current_state==FETCH)  count <= count + 2'b1;

    // output logic
    assign ready          = (current_state==IDLE) & Hit;
    assign instr          = Hit1 ? DataArr[1][Set][BlockOff] : DataArr[0][Set][BlockOff];
    assign memory_address = {Tag, Set, count, 2'b00};

    // refill the least recently used way, one word per cycle
    always_ff @(posedge clk)
        if (current_state==FETCH) begin
            DataArr[U[Set]][Set][count] <= memory_read_data;
            if (count==2'd3) TagArr[U[Set]][Set] <= Tag;
            end

    // U starts at 0 and flips after every use, so an empty way is always filled first
    always_ff @(posedge clk, posedge rst)
        if (rst) begin
             V1 <= 32'b0;
            V0 <= 32'b0;
            U  <= 32'b0;
            end
        else if (current_state==FETCH) begin
            if (count==2'd3) begin
                if (U[Set]==1'b0) V0[Set] <= 1'b1;
                else              V1[Set] <= 1'b1;
                U[Set] <= ~U[Set];
                end
            end

        else if (Hit1==1'b1) U[Set] <= 1'b0;
        else if (Hit0==1'b1) U[Set] <= 1'b1;
       

endmodule
