//Hardware trader runnung the same strategy and risk check as trader.s, just built as logic
//Strategy: if price fell, buy (+1), if price rose, sell (-1)
//Decides in the tick cycle and registers the order, so it leaves 1 cycle after the tick
module trade_engine #(
    parameter START_PRICE = 1000, //Must be the same as the value un the price_feed
    parameter POS_LIMIT = 5 //Used for the risk check. Position must be between -POS_LIMIT and +POS_LIMIT
)(
    input logic clk,
    input logic rst,

    //From the market feed
    input logic tick, 
    input logic [31:0] latest_price,

    //Orders and statistics
    output logic order_valid, //1 for one cycle when an order is sent
    output logic signed [31:0] order_side, //+1 buy, -1 sell
    output logic signed [31:0] hw_position,
    output logic [31:0] hw_latency, //tick-to-trade latency of the last order, in cycles
    output logic [31:0] hw_order_count
);

    logic [31:0] prev_price;
    logic signed [31:0] side; //Decision (buy or sell) for this tick
    logic signed [31:0] next_position; //Position after sending this order
    logic within_limit;
    logic [31:0] since_tick; //Cycles since the last tick
    logic [31:0] cycles_now; //Cycles since the last tick, counting the tick cycle as 0. Used to time latency

    //Decision logic
    always_comb begin
        side = (latest_price < prev_price) ? 32'sd1 : -32'sd1;
        next_position = hw_position + side;
        within_limit = (next_position <= POS_LIMIT) && (next_position >= -POS_LIMIT);
    end

    assign cycles_now = tick ? 32'd0 : since_tick;

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            prev_price <= START_PRICE;
            order_valid <= 0;
            order_side <= 0;
            hw_position <= 0;
            hw_latency <= 0;
            hw_order_count <= 0;
            since_tick <= 0;
        end
        else begin
            since_tick <= cycles_now + 1;
            order_valid <= 0; //Default: no order this cycle

            if (tick) begin
                prev_price <= latest_price; //Use new price as the reference
                if (within_limit) begin
                    order_valid <= 1;
                    order_side <= side;
                    hw_position <= next_position;
                    hw_order_count <= hw_order_count + 1;
                end
            end

            if (order_valid)
                hw_latency <= cycles_now; //Measured in the same manner as software latency 
        end
    end

endmodule
