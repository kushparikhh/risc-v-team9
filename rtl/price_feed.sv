//Module used to simulete market feed data with randomness coming from a 16-bit LFSR

//Able to switch beteen mean reversion market model and random market:
// mean_revert = 0: random walk (no strategy has an edge) 
// mean_revert = 1: on 1 tick in 4 the price is pulled back toward START_PRICE (a mean-reverting market)
module price_feed #(
    parameter TICK_PERIOD = 10, //Cycles between ticks. Every tick prices moves by +2, +1, -1 or -2
    parameter START_PRICE = 1000,
    //Price value always falls between min and max 
    parameter MIN_PRICE = 900, 
    parameter MAX_PRICE = 1100
)(
    input logic clk,
    input logic rst,
    input logic mean_revert,
    output logic [31:0] latest_price, 
    output logic [31:0] tick_seq, //Num of ticks so far
    output logic tick
);

    parameter COUNTER_WIDTH = $clog2(TICK_PERIOD); //Calculates bits needed for the tick counter (Ceiling of log base 2)
    parameter logic [COUNTER_WIDTH-1:0] LAST = COUNTER_WIDTH'(TICK_PERIOD - 1); //Last count before a tick cast to the counter's width

    logic [COUNTER_WIDTH-1:0] count;
    logic [15:0] lfsr;
    logic lfsr_bit;
    logic signed [2:0] step; //Should only ever be equal to -2, -1, +1 or +2
    logic [31:0] next_price;
    logic revert_now; //If 1 then this tick's step must point back toward START_PRICE

    //16-bit LFSR : steps every cycle so ticks are unpredictable
    assign lfsr_bit = lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10];

    //Map 2 random bits to a price step 
    //00 = -2,
    //01 = -1
    //10 = +1
    //11 = +2 (average 0)
    always_comb begin
        case (lfsr[1:0])
            2'b00: step = -3'sd2;
            2'b01: step = -3'sd1;
            2'b10: step = 3'sd1;
            default: step = 3'sd2;
        endcase

        //Mean reversion: if the step points away from START_PRICE, flip it
        if (revert_now && ((latest_price < START_PRICE) != (step > 0))) step = -step;
    end

    //Pull back on 1 tick in 4 (two more random bits both 1), unless already at START_PRICE
    assign revert_now = mean_revert && (lfsr[3:2] == 2'b11) && (latest_price != START_PRICE);

    //Apply the step, whilst ensuring that the price stays within the limits
    always_comb begin
        next_price = latest_price + {{29{step[2]}}, step};
        if (next_price < MIN_PRICE || next_price > MAX_PRICE)
            next_price = latest_price - {{29{step[2]}}, step}; //If we're going to exceed the limits move the other way instead
    end

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            count <= 0;
            lfsr <= 16'hAF90; //Optimal starting seed for lsfr is any non-zero value 16-bit value
            latest_price <= START_PRICE;
            tick_seq <= 0;
            tick <= 0;
        end
        else begin
            lfsr <= {lfsr[14:0], lfsr_bit};
            if (count == LAST) begin //New tick
                count <= 0;
                latest_price <= next_price;
                tick_seq <= tick_seq + 1;
                tick <= 1;
            end
            else begin
                count <= count + 1;
                tick <= 0;
            end
        end
    end

endmodule
