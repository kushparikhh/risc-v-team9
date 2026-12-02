// top-pdf_tb.cpp
// Runs the reference pdf program on the CPU and plots a0 on the Vbuddy.
// Before running: copy pdf.hex -> tb/program.hex and a .mem file -> tb/data.hex

#include "Vdut.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include "vbuddy.cpp"

Vdut* top;
VerilatedVcdC* tfp;
unsigned int ticks = 0;

const int MAX_CYCLES = 2000000;

// one full clock cycle (only the first 2000 ticks go in the waveform)
void tick() {
    for (int i = 0; i < 2; i++) {
        top->clk = !top->clk;
        top->eval();
        if (ticks < 2000) tfp->dump(ticks);
        ticks++;
    }
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    // 1. Create the CPU and the waveform file
    top = new Vdut;
    Verilated::traceEverOn(true);
    tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("pdf.vcd");

    // 2. Connect to the Vbuddy
    if (vbdOpen() != 1) return -1;
    vbdHeader("PDF");

    // 3. Reset (eval first because pc_top has an async reset)
    top->clk = 0;
    top->rst = 0;
    top->eval();
    top->rst = 1;
    tick();
    tick();
    top->rst = 0;

    // 4. Run the program and plot a0 once the histogram output starts
    bool plotting = false;
    for (int cycle = 0; cycle < MAX_CYCLES; cycle++) {
        tick();
        if (top->a0 != 0) plotting = true;
        if (plotting) vbdPlot(top->a0, 0, 255);
        if (Verilated::gotFinish() || vbdGetkey() == 'q') break;
    }

    // 5. Clean up
    vbdClose();
    tfp->close();
    delete top;
    return 0;
}
