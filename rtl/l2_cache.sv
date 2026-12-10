module l2_cache #(
    parameter int CACHE_BYTES = 8192, // total amount of data the L2 cache can store, measured in bytes
    parameter int LINE_BYTES = 16 // means each line contains 4 32-bit words. Equal to line size for L1 data cache; simplifies data transfer between caches
)(
    input logic clk,
    input logic rst,

    // L1 cache side
    // L1 sends an address and a read or write request. L2 returns data and signals when the operation is complete
    input logic req,
    input logic write_enable,
    input logic [31:0] address,
    input logic [2:0] funct3,
    input logic [31:0] write_data,

    output logic [31:0] read_data,
    output logic ready,

    // Main memory side
    // If L2 cannot find the requested data, it accesses the main memory
    output logic [31:0] memory_address,
    output logic memory_write_enable,
    output logic [31:0] memory_write_data,
    output logic [2:0] memory_funct3,
    input logic [31:0] memory_read_data
);
    // Cache configuration
    localparam int NUM_WAYS = 4;
    localparam int NUM_SETS = CACHE_BYTES / (NUM_WAYS * LINE_BYTES);

    // Address field widths
    localparam int OFFSET_BITS = $clog2(LINE_BYTES);
    localparam int INDEX_BITS = $clog2(NUM_SETS);
    localparam int TAG_BITS = 32 - INDEX_BITS - OFFSET_BITS;

    // Data storage dimensions
    localparam int LINE_BITS = LINE_BYTES * 8;
    localparam int WORDS_PER_LINE = LINE_BYTES / 4;

    // Storage Arrays

    // Data stored in each cache line
    logic [LINE_BITS-1:0] cache_data[0:NUM_SETS-1][0:NUM_WAYS-1];

    // Tag identifying the memory block in each way
    logic [TAG_BITS-1:0] cache_tag[0:NUM_SETS-1][0:NUM_WAYS-1];

    // One valid bit per way, for every set
    logic [NUM_SETS-1:0][NUM_WAYS-1:0] cache_valid;

    logic [TAG_BITS-1:0] tag;
    logic [INDEX_BITS-1:0] set_index;
    logic [OFFSET_BITS-1:0] byte_offset;

    assign tag = address[31:INDEX_BITS+OFFSET_BITS];
    assign set_index = address[OFFSET_BITS +: INDEX_BITS];
    assign byte_offset = address[OFFSET_BITS-1:0];

    // Cache hit detection
    localparam int WAY_BITS = $clog2(NUM_WAYS);

    logic [NUM_WAYS-1:0] way_hit; // indicates which of the four ways contain the requested block
    logic cache_hit; // indicates whether any way has a matching tag
    logic [WAY_BITS-1:0] hit_way; // gives index of matching way

    always_comb begin
        way_hit = '0;
        hit_way = '0;

        for (int w = 0; w < NUM_WAYS; w++) begin
            way_hit[w] = cache_valid[set_index][w] && (cache_tag[set_index][w] == tag); // checks for valid data and matching tag

            if (way_hit[w])
                hit_way = WAY_BITS'(w);
        end
    end

    assign cache_hit = |way_hit; // reduction OR: produces a 1 if at least one of the bits is one

    logic [LINE_BITS-1:0] selected_line;
    logic [31:0] selected_word;

    always_comb begin
        selected_line = '0;

        if (cache_hit)
            selected_line = cache_data[set_index][hit_way];
    end

    always_comb begin
        selected_word = '0;

        if (cache_hit)
            selected_word = selected_line[((int'(byte_offset) / 4) * 32) +: 32];
    end

    assign read_data = selected_word;

    // Three pseudo-LRU bits per set
    logic [NUM_SETS-1:0][2:0] plru;

    // Way selected for replacement
    logic [WAY_BITS-1:0] victim_way;

    always_comb begin
        victim_way = '0;

        // Prefer empty ways before evicting valid data
        if (!cache_valid[set_index][0])
            victim_way = 2'd0;
        else if (!cache_valid[set_index][1])
            victim_way = 2'd1;
        else if (!cache_valid[set_index][2])
            victim_way = 2'd2;
        else if (!cache_valid[set_index][3])
            victim_way = 2'd3;

        // All four ways are occupied: use tree-PLRU
        else if (plru[set_index][2] == 1'b0) begin
            // Left half: ways 0 and 1
            victim_way = plru[set_index][1] ? 2'd1 : 2'd0;
        end
        else begin
            // Right half: ways 2 and 3
            victim_way = plru[set_index][0] ? 2'd3 : 2'd2;
        end
    end

    // Update pseudo-LRU bits after accessing a way
    function automatic [2:0] update_plru(
        input logic [2:0] current_plru,
        input logic [WAY_BITS-1:0] accessed_way
    );

        update_plru = current_plru;

        case (accessed_way)
            2'd0: begin
                update_plru[2] = 1'b1;
                update_plru[1] = 1'b1;
            end

            2'd1: begin
                update_plru[2] = 1'b1;
                update_plru[1] = 1'b0;
            end

            2'd2: begin
                update_plru[2] = 1'b0;
                update_plru[0] = 1'b1;
            end

            2'd3: begin
                update_plru[2] = 1'b0;
                update_plru[0] = 1'b0;
            end

            default: ;
        endcase

    endfunction

    // Cache FSM states
    typedef enum logic [1:0] {
        IDLE, // check whether the requested address is cached
        REFILL, // fetch a missing cache line from main memory
        INSTALL // store the complete line in the selected way
    } state_t;

    state_t state;

    // Number of bits needed to count words in a line
    localparam int WORD_INDEX_BITS = (WORDS_PER_LINE > 1) ? $clog2(WORDS_PER_LINE) : 1;

    // Information saved when a cache miss occurs
    logic [31:0] refill_base_addr;
    logic [TAG_BITS-1:0] refill_tag;
    logic [INDEX_BITS-1:0] refill_set;
    logic [WAY_BITS-1:0] refill_victim;

    // Data collected during the refill
    logic [WORD_INDEX_BITS-1:0] word_index;
    logic [LINE_BITS-1:0] refill_line;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= IDLE;
            refill_base_addr <= '0;
            refill_tag <= '0;
            refill_set <= '0;
            refill_victim <= '0;
            refill_line <= '0;
            word_index <= '0;

            // Invalidate all cache lines and reset PLRU
            cache_valid <= '0;
            plru <= '0;
        end

        else begin
            case (state)

                IDLE: begin
                    // Handle store requests
                    if (req && write_enable) begin
                        if (cache_hit) begin
                            case (funct3)

                                3'b000: begin // sb: store byte
                                    cache_data[set_index][hit_way][(byte_offset * 8) +: 8] <= write_data[7:0];
                                end

                                3'b001: begin // sh: store halfword
                                    cache_data[set_index][hit_way][(byte_offset * 8) +: 16] <= write_data[15:0];
                                end

                                3'b010: begin // sw: store word
                                    cache_data[set_index][hit_way][(byte_offset * 8) +: 32] <= write_data[31:0];
                                end

                                default: ;
                            endcase

                            // Mark this way as recently used
                            plru[set_index] <= update_plru(plru[set_index], hit_way);
                        end

                        // On a write miss, do not allocate a cache line.
                        // The store is still forwarded to main memory.
                    end

                    // Handle read requests
                    else if (req && !write_enable) begin
                        if (cache_hit) begin
                            plru[set_index] <= update_plru(plru[set_index], hit_way);
                        end

                        else begin
                            refill_base_addr <= {address[31:OFFSET_BITS], {OFFSET_BITS{1'b0}}};
                            refill_tag <= tag;
                            refill_set <= set_index;
                            refill_victim <= victim_way;
                            word_index <= '0;
                            state <= REFILL;
                        end
                    end
                end

                REFILL: begin
                    // Store one 32-bit word from main memory
                    refill_line[(word_index * 32) +: 32] <= memory_read_data;

                    // Each clock cycle stores another 32 bit word into refill_line
                    // When all the words have been collected, we move to INSTALL state
                    if (word_index == WORD_INDEX_BITS'(WORDS_PER_LINE - 1))
                        state <= INSTALL;
                    else
                        word_index <= word_index + 1'b1;
                end

                INSTALL: begin
                    // Store the completed line in the selected way
                    cache_data[refill_set][refill_victim] <= refill_line;
                    cache_tag[refill_set][refill_victim] <= refill_tag;
                    cache_valid[refill_set][refill_victim] <= 1'b1;

                    // Mark the installed way as recently used
                    plru[refill_set] <= update_plru(plru[refill_set], refill_victim);

                    state <= IDLE;
                end

                default: state <= IDLE;

            endcase
        end
    end

    assign memory_address = (state == REFILL) ? refill_base_addr + (32'(word_index) * 32'd4) : address;
    // as word_index increases from 0 to 3, the memory address advances by four bytes each time

    // A read is complete when the requested data is cached
    assign ready = (state == IDLE) && req && (write_enable || cache_hit);

    // Forward stores to main memory
    assign memory_write_enable = !rst && (state == IDLE) && req && write_enable;
    assign memory_write_data = write_data;

    // Store size is preserved.
    // Refills always fetch full 32-bit words.
    assign memory_funct3 = (state == IDLE && req && write_enable) ? funct3 : 3'b010;

endmodule
