//Basys 3 wrapper for the pipelined RV32I CPU F1 reaction time program
//100 MHz board clock, 25 MHz CPU clock (Clocking Wizard)
//btnC = reset, btnU = reaction button, a0[7:0] are the LEDs, reaction time (ms) is shown on the 7-segment display
module fpga_top (
    input logic clk_100mhz, //W5: on-board 100 MHz oscillator
    input logic btnC, //U18: centre button = reset
    input logic btnU, //T18: up button = react
    output logic [7:0] led, //F1 lights = a0[7:0]
    output logic led_alive, //L1 (LD15): blinks while the CPU clock runs
    output logic [6:0] seg, //7-seg segments
    output logic [3:0] an, //7-seg digit enables
    output logic dp //7-seg decimal point
);

    logic clk_cpu; //25 MHz CPU clock
    logic locked; //1 once the clock is stable
    logic [1:0] rst_sync; //reset synchroniser
    logic rst_cpu;
    logic [31:0] a0;
    logic [23:0] alive_count;
    logic [3:0] digits [3:0];
    logic jump_start;

    //Clocking Wizard IP (clk_wiz_0): 100 MHz in, 25 MHz out
    clk_wiz_0 clk_gen (
        .clk_in1(clk_100mhz),
        .reset(1'b0),
        .clk_out1(clk_cpu),
        .locked(locked)
    );

    always_ff @(posedge clk_cpu, posedge btnC) begin
        if (btnC) rst_sync <= 2'b11;
        else rst_sync <= {rst_sync[0], ~locked};
    end
    assign rst_cpu = rst_sync[1];

    //The CPU
    top #(
        .DATA_MEM_ADDRESS_WIDTH(6), //64 bytes
        .IMEM_FILE("C:/fpga/risc-v-team9/fpga/program.hex")
    ) cpu (
        .clk(clk_cpu),
        .rst(rst_cpu),
        .trigger(1'b0), //F1 starts automatically after reset
        .a0(a0),
        .MMIO_addr(),
        .MMIO_wdata(),
        .MMIO_we(),
        .MMIO_re(),
        .MMIO_rdata(32'b0)
    );

    assign led = a0[7:0];

    //Reaction timer
    //Starts at lights out, stops on btnU
    reaction_timer #(
        .CYCLES_PER_MS(25000)
    ) timer (
        .clk(clk_cpu),
        .rst(rst_cpu),
        .lights(a0[7:0]),
        .btn(btnU),
        .digits(digits),
        .jump_start(jump_start)
    );

    //7-seg display
    //Reaction time in ms, or dashes for a jump start
    seg7_display display (
        .clk(clk_cpu),
        .digits(digits),
        .dashes(jump_start),
        .seg(seg),
        .an(an),
        .dp(dp)
    );

    //Heartbeat LED to show board is running 
    always_ff @(posedge clk_cpu) alive_count <= alive_count + 1;
    assign led_alive = alive_count[23];

endmodule