//Profit and loss (P&L) tracker which measures how well the trading strategy is doing
//Cash: buying spends the price, selling earns it
module pnl_tracker (
    input logic clk,
    input logic rst,

    //From the trade engine
    input logic order_valid, //Value is 1 for one cycle when an order is sent
    input logic signed [31:0] order_side, //+1 buy, -1 sell
    input logic signed [31:0] position, //position after the order

    //From the market feed
    input logic [31:0] latest_price,
    output logic signed [31:0] cash,
    output logic signed [31:0] pnl //P&L = cash + (position * price), which is cash plus the current market value of what we hold
);

    logic signed [31:0] price; //prices are 900-1100, so they fit as positive signed values

    assign price = latest_price;

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            cash <= 0;
            pnl <= 0;
        end
        else begin
            if (order_valid) begin
                if (order_side > 0) cash <= cash - price; //Buy, therefore pay the price
                else cash <= cash + price; //Sell, therefore receive the price
            end
            pnl <= cash + position * price;
        end
    end

endmodule
