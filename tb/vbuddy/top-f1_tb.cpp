// top-f1_tb.cpp
// Runs the F1 lights program and shows a0 on the Vbuddy LED bar.
// Before running: ./assemble.sh f1/f1.s

#include "Vdut.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include "vbuddy.cpp"
#include <unistd.h>

Vdut* top;
VerilatedVcdC* tfp;
unsigned int ticks = 0;

const int MAX_CYCLES = 50000000;
const int HOLD_MS = 400;

void vbdBar(int v) {
    char msg[80];
    std::sprintf(msg, "$B,%d\n", v);
    serial.writeString(msg); ack();
}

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
    tfp->open("f1.vcd");

    // 2. Connect to the Vbuddy
    if (vbdOpen() != 1) return -1;
    vbdHeader("F1 Lights");

    // 3. Reset
    top->clk = 0;
    top->rst = 0;
    top->trigger = 0;
    top->eval();
    top->rst = 1;
    tick();
    tick();
    top->rst = 0;

    // 4. Show a0 on the LED bar whenever it changes
    unsigned int last = 0xFFFFFFFF;
    for (int cycle = 0; cycle < MAX_CYCLES; cycle++) {
        tick();
        if (top->a0 != last) {
            last = top->a0;
            vbdBar(last & 0xFF);
            usleep(HOLD_MS * 1000);
        }
        if (Verilated::gotFinish() || vbdGetkey() == 'q') break;
    }

    // 5. Clean up
    vbdClose();
    tfp->close();
    delete top;
    return 0;
} 