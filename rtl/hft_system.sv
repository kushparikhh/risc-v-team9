/* verilator lint_off UNUSED */
//Complete HFT system with the CPU running trader.s, the HFT peripheral and the hardware trade engine
//Both traders see the same market feed, so their positions should always end up equal
module hft_system #(
    parameter TICK_PERIOD = 200, //Cycles between prices. Large enough to leave software time to react
    parameter DATA_MEM_ADDRESS_WIDTH = 17,
    parameter IMEM_FILE = "program.hex" //Should contain trader.s, assembled
)(
    input logic clk,
    input logic rst,
     input logic mean_revert, //DEtermines market mode

    output logic [31:0] a0, //software position, from trader.s
    output logic [31:0] latest_price,
    output logic signed [31:0] sw_position,
    output logic signed [31:0] hw_position,
    output logic [31:0] sw_latency,
    output logic [31:0] hw_latency,
    output logic [31:0] sw_order_count,
    output logic [31:0] hw_order_count,
    output logic positions_match, //Equal to 1 when both traders hold the same position
    output logic signed [31:0] pnl
);

    //MMIO bus between the CPU and hft_io
    logic [31:0] MMIO_addr;
    logic [31:0] MMIO_wdata;
    logic [31:0] MMIO_rdata;
    logic MMIO_we;
    logic MMIO_re; //Not read in this module
    logic signed [31:0] cash; //Not read in this module

    logic order_valid; 
    logic signed [31:0] order_side; 
    logic tick;

    top #(
        .DATA_MEM_ADDRESS_WIDTH(DATA_MEM_ADDRESS_WIDTH),
        .IMEM_FILE(IMEM_FILE)
    ) cpu (
        .clk(clk),
        .rst(rst),
        .trigger(1'b0),
        .a0(a0),
        .MMIO_addr(MMIO_addr),
        .MMIO_wdata(MMIO_wdata),
        .MMIO_we(MMIO_we),
        .MMIO_re(MMIO_re),
        .MMIO_rdata(MMIO_rdata)
    );

    hft_io #(
        .TICK_PERIOD(TICK_PERIOD)
    ) io (
        .clk(clk),
        .rst(rst),
        .mean_revert(mean_revert),
        .MMIO_addr(MMIO_addr),
        .MMIO_wdata(MMIO_wdata),
        .MMIO_we(MMIO_we),
        .MMIO_rdata(MMIO_rdata),
        .latest_price(latest_price),
        .tick(tick),
        .position(sw_position),
        .sw_latency(sw_latency),
        .order_count(sw_order_count)
    );

    trade_engine engine (
        .clk(clk),
        .rst(rst),
        .tick(tick),
        .latest_price(latest_price),
        .order_valid(order_valid),
        .order_side(order_side),
        .hw_position(hw_position),
        .hw_latency(hw_latency),
        .hw_order_count(hw_order_count)
    );

    pnl_tracker pnl_inst (
        .clk(clk),
        .rst(rst),
        .order_valid(order_valid),
        .order_side(order_side),
        .position(hw_position),
        .latest_price(latest_price),
        .cash(cash),
        .pnl(pnl)
    );

    assign positions_match = (sw_position == hw_position);

endmodule
