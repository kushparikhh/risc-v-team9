module data_cache (
    input logic clk,
    input logic rst,

    // CPU side
    input logic req, // indicates CPU wants a memory operation
    input logic write_enable,
    input logic [31:0] address,
    input  logic [2:0]  funct3,
    input logic [31:0] write_data,

    output logic [31:0] read_data,
    output logic ready, // indicates the CPU request has completed

    // Main memory side
    output logic [31:0] memory_address,
    output logic        memory_write_enable,
    output logic [31:0] memory_write_data,
    output logic [2:0]  memory_funct3, // selects memory access size
    output logic memory_req,
    input  logic memory_ready,
    input  logic [31:0] memory_read_data
);

    logic [20:0] tag;
    logic [6:0]  set_index;
    logic [3:0]  byte_offset;

    assign tag = address[31:11];
    assign set_index = address[10:4];
    assign byte_offset = address[3:0];

    logic [127:0] cache_data [0:127][0:1];
    logic [20:0] cache_tag [0:127][0:1];
    logic [127:0][1:0] cache_valid;

    logic hit_way0;
    logic hit_way1;

    assign hit_way0 = cache_valid[set_index][0] && tag == cache_tag[set_index][0];
    assign hit_way1 = cache_valid[set_index][1] && tag == cache_tag[set_index][1];

    logic cache_hit;
    assign cache_hit = hit_way0 || hit_way1;

    logic [127:0] selected_line;

    // ternary operator: if hit_way0 is high, way 0 is selected
    // if hit_way0 is low, it checks if hit_way1 is high and if it is, it selects way 1
    // if neither are high, selected_line is assigned 0
    assign selected_line = hit_way0 ? cache_data[set_index][0] : hit_way1 ? cache_data[set_index][1] : 128'b0; // ternary operator

    logic [31:0] selected_word;
    logic [7:0] selected_byte;
    logic [15:0] selected_halfword;

    assign selected_word = selected_line[(8 * byte_offset) +: 32];
    assign selected_byte = selected_line[(8 * byte_offset) +: 8];
    assign selected_halfword = selected_line[(8 * byte_offset) +: 16];

    logic [31:0] signed_byte;
    logic [31:0] unsigned_byte;
    logic [31:0] signed_halfword;
    logic [31:0] unsigned_halfword;

    assign signed_byte = {{24{selected_byte[7]}}, selected_byte};
    assign unsigned_byte = {24'b0, selected_byte};
    assign signed_halfword = {{16{selected_halfword[15]}}, selected_halfword};
    assign unsigned_halfword = {16'b0, selected_halfword};

    always_comb begin
        read_data = 32'b0;

        if (cache_hit) begin
            case (funct3)
                3'b000: begin
                    read_data = signed_byte;
                end
                3'b001: begin
                    read_data = signed_halfword;
                end
                3'b010: begin
                    read_data = selected_word;
                end
                3'b100: begin
                    read_data = unsigned_byte;
                end
                3'b101: begin
                    read_data = unsigned_halfword;
                end
                default: read_data = 32'b0;
            endcase
        end
    end

    typedef enum logic [1:0] {
        IDLE,
        REFILL,
        INSTALL
    } state_t;

    state_t state;

    // The following registers will hold the starting address, tag and set index of any missing cache lines
    logic [31:0] refill_base_addr;
    logic [20:0] refill_tag;
    logic [6:0]  refill_set;

    logic [31:0] line_address;
    logic [1:0] word_index;
    logic [127:0] refill_line;

    assign line_address = {address[31:4], 4'b0};

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            // Reset FSM and refill registers
            state <= IDLE;
            word_index <= 2'b00;
            refill_base_addr <= 32'b0;
            refill_tag <= 21'b0;
            refill_set <= 7'b0;

            // Invalidate every cache line
            cache_valid <= '0;
            lru <= '0;
        end
        else begin
            case (state)

                IDLE: begin

                    if (req && write_enable) begin
                        if (cache_hit) begin
                            case (funct3)
                                3'b000: begin // sb
                                    cache_data[set_index][hit_way_select]
                                            [(byte_offset * 8) +: 8]
                                            <= write_data[7:0];
                                end

                                3'b001: begin // sh: store halfword (16 bits)
                                    cache_data[set_index][hit_way_select]
                                            [(byte_offset * 8) +: 16]
                                            <= write_data[15:0];
                                end

                                3'b010: begin // sw: store word (32 bits)
                                    cache_data[set_index][hit_way_select]
                                            [(byte_offset * 8) +: 32]
                                            <= write_data[31:0];
                                end

                                default: ; // No cache write for unsupported store types
                            endcase

                            // Mark the other way as least recently used
                            lru[set_index] <= ~hit_way_select;
                        end
                    end
                    // Read hit: update LRU
                    else if (req && cache_hit) begin
                        if (hit_way0)
                            lru[set_index] <= 1'b1;
                        else if (hit_way1)
                            lru[set_index] <= 1'b0;
                    end

                    // Read miss: start fetching a cache line
                    else if (req && !cache_hit) begin
                        refill_base_addr <= line_address;
                        refill_tag <= tag;
                        refill_set <= set_index;
                        word_index <= 2'b00;
                        state <= REFILL;
                    end
                end

                REFILL: begin

                    if (memory_ready) begin
                        // Store the current 32-bit memory word
                        refill_line[(word_index * 32) +: 32]
                            <= memory_read_data;

                        if (word_index == 2'd3)
                            state <= INSTALL;
                        else
                            word_index <= word_index + 2'd1;
                    end
                end

                INSTALL: begin
                    // Install the completed cache line
                    cache_data[refill_set][victim_way] <= refill_line;
                    cache_tag[refill_set][victim_way] <= refill_tag;
                    cache_valid[refill_set][victim_way] <= 1'b1;

                    // Other way becomes least recently used
                    lru[refill_set] <= ~victim_way;

                    state <= IDLE;
                end

                default: state <= IDLE;

            endcase
        end
    end

    logic [127:0] lru; // least recently used array
    logic victim_way; // indicates where the new cache line should be installed
    always_comb begin
        if (!cache_valid[refill_set][0]) begin
            victim_way = 1'b0;
        end
        else if (!cache_valid[refill_set][1]) begin
            victim_way = 1'b1;
        end
        else begin
            victim_way = lru[refill_set];
        end
    end

    assign ready = (state == IDLE) && req && (write_enable ? memory_ready : cache_hit);

    assign memory_req = (state == REFILL) || ((state == IDLE) && req && write_enable);

    // During refill, read the four words of the missing line.
    // Otherwise, use the CPU's requested address.
    assign memory_address = (state == REFILL) ? refill_base_addr + (4 * word_index) : address;

    // Write to main memory when the CPU issues a store
    assign memory_write_enable = (state == IDLE) && req && write_enable;

    // Forward the CPU's write data
    assign memory_write_data = write_data;

    // Stores retain their size; refills always read full words
    assign memory_funct3 = (state == IDLE && req && write_enable) ? funct3 : 3'b010;

    logic hit_way_select; // assigns which way selects the data

    assign hit_way_select = hit_way0 ? 1'b0 : 1'b1;
endmodule
