## FPGA 
Branch: [`fpga`](https://github.com/kushparikhh/risc-v-team9/tree/fpga) (commits [`7b37aab`](https://github.com/kushparikhh/risc-v-team9/commit/7b37aab), [`9ecebc0`](https://github.com/kushparikhh/risc-v-team9/commit/9ecebc0) and [`f7bc337`](https://github.com/kushparikhh/risc-v-team9/commit/f7bc337)).

To show that our pipelined CPU works on real hardware, I synthesised it for my personal Digilent Basys 3 board (Artix-7 `xc7a35tcpg236-1`) using Vivado. The CPU runs at 25 MHz and meets timing with 11.7 ns of slack. To demonstrate it, I wrote an F1 reaction time game based on the reaction time challenge from Lab 3, but rewritten so the light sequence runs as a RISC-V program on our CPU, using the Basys 3's own LEDs and display instead of Vbuddy. The CPU lights the 8 LEDs one by one, holds them for a random time, then turns them all off. A hardware reaction timer then shows how long the player took to press the button in milliseconds.

### Demo

https://github.com/user-attachments/assets/2bd373ef-8f64-42d4-8397-f3cbbac70ff1

### Design

`fpga/fpga_top.sv` wraps the CPU with everything the board needs:

#### Blocks

| Block | Purpose | Why it's needed |
|---|---|---|
| Clocking Wizard (`clk_wiz_0`) | Takes the board's 100 MHz clock and turns it into the 25 MHz CPU clock, and raises `locked` once it is stable | The CPU's longest path takes about 28 ns, meaing it can't finish within one 10 ns cycle at 100 MHz. At 25 MHz each cycle is 40 ns, leaving a large enough margin |
| Reset synchroniser | Holds the CPU in reset until `locked` is high, and releases reset cleanly on a clock edge | The clock is unstable while the Clocking Wizard starts up and the reset button can be released at any time. Releasing reset on a clock edge makes every flip-flop leave reset in the same cycle |
| `top` (the CPU) | The pipelined CPU from `main`, running `f1_fpga.s` | Runs the F1 light sequence and random hold |
| `reaction_timer.sv` | Starts timing when the lights go out and stops when the button is pressed | The CPU has no input from the button, so timing is done in hardware, which also counts exact milliseconds |
| `seg7_display.sv` | Shows the reaction time on the 4-digit 7-segment display | The four digits share the same segment pins, so only one can be lit at a time. This block switches between them fast enough that all four appear lit |
| Heartbeat | Blinks LD15 so it is obvious the clock is running | Primarily for debugging as it tells "the clock isn't running" apart from "the program is stuck" |

#### Board inputs and outputs

| Board input / output | Use |
|---|---|
| `btnC` | Reset |
| `btnU` | Reaction button |
| LD0 to LD7 | F1 lights (`a0[7:0]`) |
| 7-segment display | Reaction time in ms, or `----` for a jump start (button pressed too early) |

`fpga/basys3.xdc` maps each port to its pin on the board (taken from Digilent's Basys 3 master XDC) and tells Vivado the board clock is 100 MHz.

### Changes to the CPU

Only a couple small changes were needed, and simulation is unaffected since each one defaults to the old behaviour:

- **Smaller data memory**: The original 128 KB data memory used over 200% of the FPGA's LUTs. As its reads are combinational, Vivado can't map it to block RAM meaning it builds it from logic instead. Since `f1_fpga.s` never uses data memory, I added a `DATA_MEM_ADDRESS_WIDTH` parameter to `top.sv` and set it to 6 (64 bytes) for the FPGA. Simulation keeps the default of 17.
- **Program file path**: Vivado does not run from the `tb/` folder, so `$readmemh("program.hex")` found nothing and the CPU ran an empty program. To fix this I added an `IMEM_FILE` parameter so the FPGA build can pass the full path to `fpga/program.hex`.
- **`data.hex` only loaded in simulation**: Loading the test data at `0x10000` only makes sense with the full size memory, so the `$readmemh` in `data_mem.sv` is now inside a `generate` block that only applies when the width is 17.

### F1 reaction game

**`f1_fpga.s`**: One light comes on every 0.5s. The hold before lights out is randomised to prevent players learning the timing using a 7-bit LFSR that is stepped once per light. Its value then sets the extra hold (0.5s plus up to about 2.7s). After lights out the CPU waits 4s so the result can be read, then starts a new round. At 25 MHz, the `delay` loop takes 4 cycles per iteration, so 0.5s is equivalent to 3,125,000 iterations.

**`reaction_timer.sv`** watches `a0` and the button:

```sv
assign lights_out = (lights_prev == 8'hFF) && (lights == 8'h00); //All lights on last cycle, all lights off now
assign btn_press = btn_sync[1] & ~btn_sync[2]; //Button pressed now, not pressed last cycle
```

- The button is not synchronised to the clock, so it goes through two flip-flops before it is used, and a third flip-flop detects the moment it is pressed.
- When `lights_out` goes high, the timer clears and starts counting. Every 25,000 cycles (1 ms) it adds 1 to the display.
- The count is kept directly in BCD (four decimal digits), so it can go straight to the display without converting from binary. A digit at 9 rolls over to 0 and carries into the next one, up to 9999 ms.
- Pressing the button before lights out is a jump start, and the display shows `----`.

### Results

| | |
|---|---|
| Clock | 25 MHz (40 ns period) |
| Worst negative slack (setup) | 11.7 ns, so the longest path takes about 28 ns |
| Worst hold slack | 0.055 ns (met) |
| LUTs | 3,694 of 20,800 (17.8%) |
| Flip-flops | 2,210 of 41,600 (5.3%) |
| Latches | 0 |

**Timing summary (Vivado):** Every setup, hold and pulse width check is met, with no failing endpoints.

<img width="962" height="208" alt="Timing Summary" src="https://github.com/user-attachments/assets/ebd40ccd-735a-40e2-9fd8-a3bece405e71" />

**Utilisation (Vivado):** The design uses under a fifth of the FPGA's logic.

<img width="589" height="274" alt="LUTs and Flip-Flops" src="https://github.com/user-attachments/assets/40f2b52a-bdd2-4032-a2a8-1f8d9af761ae" />

### Issues encountered

- **CPU running an empty program**: Initially, the LEDs never changed because `$readmemh` could not find `program.hex` when run from Vivado. This was fixed with the `IMEM_FILE` parameter and a full path.
- **Design too large for the FPGA**: Synthesis reported over 200% LUT usage, coming almost entirely from the data memory. This was fixed by shrinking it to 64 bytes for the FPGA build.
- **Bitstream failing DRC**: At first, generating the bitstream failed because the ports had no pins assigned, since I had not added the XDC file to the Vivado project.
- **Timer not running**: The lights went out but the display stayed at 0 since my `assign lights_out` line was missing, meaning the timer never started. `verilator -Wall` reported `lights_out` as undriven, which pointed straight to it.

**Note: The FPGA build was mostly developed in Vivado and committed once it was working on the board, which is why the branch has only a few commits.**
