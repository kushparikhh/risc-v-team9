 /* verilator lint_off UNUSED */

//HFT peripheral block representing the CPU's memory-mapped view of the "exchange"
//Register map with base address 0xFFFF0000:
//  0x00 TICK_SEQ    (read)  number of ticks so far: changes when a new price arrives
//  0x04 PRICE       (read)  latest price
//  0x08 ORDER       (write) send an order: +1 = buy, -1 = sell
//  0x0C POSITION    (read)  current position (signed), updated by every order
//  0x10 SW_LATENCY  (read)  tick-to-trade latency of the last software order, in cycles
module hft_io #(
    parameter TICK_PERIOD = 10
)(
    input logic clk,
    input logic rst,
     input logic mean_revert, //Determines market mode

    //MMIO bus from the CPU
    input logic [31:0] MMIO_addr,
    input logic [31:0] MMIO_wdata,
    input logic MMIO_we,
    output logic [31:0] MMIO_rdata,

    //Outputs for the hardware trade engine and the display
    output logic [31:0] latest_price,
    output logic tick,
    output logic signed [31:0] position,
    output logic [31:0] sw_latency, //Software latency
    output logic [31:0] order_count
);

    logic [31:0] tick_seq;
    logic [31:0] since_tick; //Cycles since the last tick
    logic [31:0] cycles_now; //Cycles since the last tick, counting the tick cycle as 0
    logic order_write;

    price_feed #(
        .TICK_PERIOD(TICK_PERIOD)
    ) feed (
        .clk(clk),
        .rst(rst),
        .mean_revert(mean_revert),
        .latest_price(latest_price),
        .tick_seq(tick_seq),
        .tick(tick)
    );

    //A store to ORDER (offset 0x08)
    assign order_write = MMIO_we && (MMIO_addr[7:0] == 8'h08);

    //Latency timer. Starts at 0 in the cycle a tick arrives, then counts up
    assign cycles_now = tick ? 32'd0 : since_tick;

    //Select the register to read from based on the low address bits
    always_comb begin
        case (MMIO_addr[7:0])
            8'h00: MMIO_rdata = tick_seq;
            8'h04: MMIO_rdata = latest_price;
            8'h0C: MMIO_rdata = position;
            8'h10: MMIO_rdata = sw_latency;
            default: MMIO_rdata = 32'd0;
        endcase
    end

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            since_tick <= 0;
            position <= 0;
            sw_latency <= 0;
            order_count <= 0;
        end
        else begin
            since_tick <= cycles_now + 1;
            if (order_write) begin
                position <= position + MMIO_wdata; //+1 buy, -1 sell
                sw_latency <= cycles_now; //How long software took to react to the tick
                order_count <= order_count + 1;
            end
        end
    end

endmodule
