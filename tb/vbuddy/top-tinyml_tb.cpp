// Runs the TinyML program and shows each image and its guess on the Vbuddy.
// Before running, ./assemble.sh asm/13_tinyml.s and copy reference/tinyml.mem to tb/data.hex
// Press the rotary button to go to the next image.

#include "Vdut.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include "vbuddy.cpp"

Vdut* top;
VerilatedVcdC* tfp;
unsigned int ticks = 0;

const int MAX_CYCLES = 100000;
unsigned char mem[2048];   // copy of tinyml.mem, only used to draw the images and check answers

// one full clock cycle 
void tick() {
    for (int i = 0; i < 2; i++) {
        top->clk = !top->clk;
        top->eval();
        if (ticks < 2000) tfp->dump(ticks);
        ticks++;
    }
}

// print the image(8 by 8 wide) in the terminal, the images start at byte 1288
void drawImage(int image) {
    for (int row = 0; row < 8; row++) {
        for (int col = 0; col < 8; col++) {
            int pixel = mem[1288 + image * 64 + row * 8 + col];   // 0 to 16
            if (pixel > 8)      printf("##");
            else if (pixel > 0) printf("..");
            else                printf("  ");
        }
        printf("\n");
    }
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    // 1. Create the CPU and the waveform file
    top = new Vdut;
    Verilated::traceEverOn(true);
    tfp = new VerilatedVcdC;
    top->trace(tfp, 99);
    tfp->open("tinyml.vcd");

    // 2. Read the same data file the CPU uses
    FILE* f = fopen("data.hex", "r");
    unsigned int byte;
    int n = 0;
    while (n < 2048 && fscanf(f, "%x", &byte) == 1) {
        mem[n] = byte;
        n++;
    }
    fclose(f);

    // 3. Connect to the Vbuddy
    if (vbdOpen() != 1) return -1;
    vbdHeader("TinyML");
    vbdSetMode(1);   // button is a one shot flag

    // 4. Reset 
    top->clk = 0;
    top->rst = 0;
    top->eval();
    top->rst = 1;
    tick();
    tick();
    top->rst = 0;

    // 5. Run the program, every time a0 changes show the new guess
    int last = 0;
    int shown = 0;
    for (int cycle = 0; cycle < MAX_CYCLES; cycle++) {
        tick();
        if ((int)top->a0 != last) {
            last = top->a0;
            if (shown < 10) {
                int image = last >> 4;     // a0 = image * 16 + guess
                int guess = last & 0xF;
                int answer = mem[1928 + image];   // the answers start at byte 1928

                printf("\nimage %d\n", image);
                drawImage(image);
                printf("guess %d, answer %d\n", guess, answer);

                vbdHex(4, image);
                vbdHex(1, guess);
                if (guess == answer) vbdHeader("right");
                else                 vbdHeader("wrong");

                shown++;
                while (!vbdFlag()) {}   // wait for the button
            }
            else {
                printf("\n%d out of 10 right\n", last);
                vbdHeader("done");
            }
        }
        if (Verilated::gotFinish() || vbdGetkey() == 'q') break;
    }

    // 6. Finish
    vbdClose();
    tfp->close();
    delete top;
    return 0;
}