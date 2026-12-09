/* verilator lint_off UNUSED */
//Basys 3 wrapper for the HFT demo, comparing the software trader (CPU running trader.s) vs hardware trade engine
//100 MHz board clock -> 25 MHz system clock (Clocking Wizard)
//btnC = reset

//switches[1:0] picks what the 7-segment display shows:
//00 = software latency (cycles), 01 = hardware latency (cycles), 10 = price, 11 = position (signed)
//switches[2] = 1 shows P&L instead
//switches[3] = market model: 0 = random walk, 1 = mean-reverting

//LEDs:
//led[4:0] = position size as a bar
//led[5] = position is short (negative)
//led[6] = mean-reverting market
//led[7] = hardware and software positions match
//led_alive = heartbeat
module fpga_hft_top (
    input logic clk_100mhz, //W5: on-board 100 MHz oscillator
    input logic btnC, //U18: centre button = reset
    input logic [3:0] switches, //V17, V16, W16, W17: display select, P&L, market
    output logic [7:0] led,
    output logic led_alive, //L1 (LD15): blinks while the clock runs
    output logic [6:0] seg, //7-segment segments
    output logic [3:0] an, //7-segment digit enables
    output logic dp //7-segment decimal point
);

    localparam logic [3:0] BLANK = 4'hF; //seg7_display shows nothing for codes it doesn't know
    localparam logic [3:0] MINUS = 4'hA;

    logic clk_sys; //25 MHz system clock
    logic locked; //1 once the clock is stable
    logic [1:0] rst_sync; //Reset synchroniser
    logic rst_sys;
    logic [3:0] switch_meta, switch_sync; //switch synchroniser
    logic [23:0] alive_count;

    //Results from the HFT system
    logic [31:0] latest_price; //Only the low 14 bits are displayed (prices stay within 900-1100)
    logic [31:0] sw_latency;
    logic [31:0] hw_latency;
    logic [31:0] sw_order_count;
    logic [31:0] hw_order_count;
    logic signed [31:0] sw_position;
    logic signed [31:0] hw_position;
    logic [31:0] a0; //Software position as trader.s sees it: the hft_io register is used instead
    logic [31:0] show_size; //Size of the value without its sign (bin2bcd only takes positive numbers)
    logic positions_match;
    logic signed [31:0] pnl; //Signed: the display checks pnl < 0

    //Display path
    logic [3:0] position_size; //At most 5
    logic position_short; //Value of 1 means position is negative
    logic signed [31:0] show_signed; //Value picked by the switches
    logic [13:0] show_value; //Value to display, before BCD conversion
    logic show_minus;
    logic [15:0] bcd;
    logic [3:0] digits [3:0];

    //Clocking Wizard IP (clk_wiz_0): 100 MHz in, 25 MHz out
    clk_wiz_0 clk_gen (
        .clk_in1(clk_100mhz),
        .reset(1'b0),
        .clk_out1(clk_sys),
        .locked(locked)
    );

    //Reset
    always_ff @(posedge clk_sys, posedge btnC) begin
        if (btnC) rst_sync <= 2'b11;
        else rst_sync <= {rst_sync[0], ~locked};
    end
    assign rst_sys = rst_sync[1];

    //Switches are asynchronous to the clock: pass them through 2 flip-flops
    always_ff @(posedge clk_sys) begin
        switch_meta <= switches;
        switch_sync <= switch_meta;
    end

    //HFT system: CPU + hft_io + trade_engine
    hft_system #(
        .TICK_PERIOD(5000000), //New price every 0.2 s at 25 MHz
        .DATA_MEM_ADDRESS_WIDTH(6), //64 bytes
        .IMEM_FILE("C:/fpga/risc-v-team9/fpga/hft_program.hex")
    ) system (
        .clk(clk_sys),
        .rst(rst_sys),
        .mean_revert(switch_sync[3]),
        .a0(a0),
        .latest_price(latest_price),
        .sw_position(sw_position),
        .hw_position(hw_position),
        .sw_latency(sw_latency),
        .hw_latency(hw_latency),
        .sw_order_count(sw_order_count),
        .hw_order_count(hw_order_count),
        .positions_match(positions_match),
        .pnl(pnl)
    );

    //Position as sign + size (the hardware engine's, which matches the software's)
    assign position_short = hw_position < 0;
    assign position_size = position_short ? 4'(-hw_position) : 4'(hw_position);

    //Pick what to display
    always_comb begin
        if (switch_sync[2]) show_signed = pnl;
        else begin
            case (switch_sync[1:0])
                2'b00: show_signed = sw_latency;
                2'b01: show_signed = hw_latency;
                2'b10: show_signed = latest_price;
                default: show_signed = hw_position;
            endcase
        end
    end

    //Split into sign and size
    always_comb begin
        show_minus = show_signed < 0;
        show_size = show_minus ? 32'(-show_signed) : 32'(show_signed);
        if (show_minus && show_size > 999) show_value = 14'd999;
        else if (show_size > 9999) show_value = 14'd9999;
        else show_value = show_size[13:0];
    end

    bin2bcd converter (
        .x(show_value),
        .BCD(bcd)
    );

    //BCD digits for the display with leading zeros blank
    //The minus sign goes in first blank digit
    always_comb begin
        digits[0] = bcd[3:0]; //units always shown, so 0 shows as "0"
        digits[1] = (bcd[15:4] == 0) ? BLANK : bcd[7:4];
        digits[2] = (bcd[15:8] == 0) ? BLANK : bcd[11:8];
        digits[3] = (bcd[15:12] == 0) ? BLANK : bcd[15:12];
        if (show_minus) begin
            if (bcd[15:4] == 0) digits[1] = MINUS;
            else if (bcd[15:8] == 0) digits[2] = MINUS; 
            else digits[3] = MINUS;
        end
    end

    seg7_display display (
        .clk(clk_sys),
        .digits(digits),
        .dashes(1'b0),
        .seg(seg),
        .an(an),
        .dp(dp)
    );

    //LEDs: position bar, short flag, match flag, market mode
    always_comb begin
        led[4:0] = 5'(5'b11111 >> (5 - position_size)); //position_size LEDs lit from the right
        led[5] = position_short;
        led[6] = switch_sync[3];
        led[7] = positions_match;
    end

    //Heartbeat LED to show board is running 
    always_ff @(posedge clk_sys) alive_count <= alive_count + 1;
    assign led_alive = alive_count[23];

endmodule
