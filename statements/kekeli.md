# Personal Statement: Kekeli Anyansah

## Contributions

**Single-cycle CPU**
- I wrote the program counter (`pc_reg`, `pc_top` and its next-PC multiplexer)

**Pipelined CPU**
- I converted the single-cycle CPU into a 5-stage pipeline, writing the four pipeline registers and moving the branch decision into Execute ([`18a29d4`](https://github.com/kushparikhh/risc-v-team9/commit/18a29d4), [`4c10713`](https://github.com/kushparikhh/risc-v-team9/commit/4c10713), [`8353534`](https://github.com/kushparikhh/risc-v-team9/commit/8353534), [`83aa43d`](https://github.com/kushparikhh/risc-v-team9/commit/83aa43d)).
- I designed the hazard unit, which handles forwarding from Memory and Writeback, the load-use stall and the branch flush, and wrote its testbench (10 tests). Additionally, I updated the PC and control unit testbenches for their new interfaces ([`ceff5c1`](https://github.com/kushparikhh/risc-v-team9/commit/ceff5c1), [`996c050`](https://github.com/kushparikhh/risc-v-team9/commit/996c050)).
- It passes all 11 CPU tests, runs `pdf` and F1 unchanged, and I measured its CPI of 1.50 on `pdf`, accounting for every extra cycle as a load-use stall or a taken branch.

**FPGA**
- I synthesised the pipelined CPU for my Basys 3 board in Vivado at 25 MHz, adding the clocking, reset synchronisation, pin constraints and the changes to `top.sv` needed for it to fit (timing met with 11.7 ns of slack, 18% of LUTs) ([`9ecebc0`](https://github.com/kushparikhh/risc-v-team9/commit/9ecebc0), [`f7bc337`](https://github.com/kushparikhh/risc-v-team9/commit/f7bc337)).
- I wrote an F1 reaction time game for it. It's composed of a RISC-V program with a random hold and a hardware reaction timer that shows the result in milliseconds on the 7-segment display ([`9ecebc0`](https://github.com/kushparikhh/risc-v-team9/commit/9ecebc0)).

**HFT engine**
- I added memory-mapped I/O to the CPU and built a tick-to-trade system on top of it consisting of a simulated price feed, a memory-mapped peripheral, a software trader in RISC-V assembly and a hardware trade engine running the same strategy ([`ada4b04`](https://github.com/kushparikhh/risc-v-team9/commit/ada4b04), [`d4aa181`](https://github.com/kushparikhh/risc-v-team9/commit/d4aa181)).
- Both traders make identical trades, but the hardware reacts in 1 cycle against about 15 for the software. I added a P&L tracker and a mean-reverting market model, showing that the strategy breaks even on a random walk and only profits when its assumption holds ([`ff5b131`](https://github.com/kushparikhh/risc-v-team9/commit/ff5b131), [`1080bcb`](https://github.com/kushparikhh/risc-v-team9/commit/1080bcb)).
- I wrote unit tests for every new module and a system test that checks both traders match on every tick, then ran the whole system on the Basys 3 board ([`3d39c8f`](https://github.com/kushparikhh/risc-v-team9/commit/3d39c8f)).

**Documentation**
- I wrote the docs pages for the pipeline, FPGA and HFT engine, and their sections in the README.

## What I Learned

- How a pipeline actually handles hazards, and how much each one costs.
- What changes when you take a design from simulation to running on physical hardware. You have to take into account clock generation, synchronising inputs from buttons and switches, timing reports and fitting into the resources available. The memory that worked fine in Verilator used over 200% of the FPGA's LUTs.
- How a CPU talks to the outside world through memory-mapped I/O, and why trading firms move latency-critical logic out of software and into hardware.

## Mistakes

- I relied too much on unit tests. The hazard unit passed all of its tests while the CPU still failed, because I had never instantiated it in `top.sv`. Running `verilator -Wall` found it straight away, and since then I lint before every commit.
- I developed the FPGA build mostly in Vivado and only committed once it worked on the board, so the branch history doesn't show how it was built. Committing each step would have made my progress easier to follow and my mistakes easier to undo.

## Reflections

Overall, I'm very proud of what the team built in the time we had, and I enjoyed going beyond the brief with my own extensions. Taking the CPU off the simulator and onto real hardware taught me a lot about hardware engineering, and seeing the pipeline run on my own board, then using it to compare a software trader with a hardware one, made the theory from the module feel much more real.

If I did this again, I would commit smaller steps more often and plan how each part would be tested before writing it. With more time, I would measure the maximum clock speed of the single-cycle and pipelined CPUs on the FPGA, since our results only compare cycle counts and not real execution time, and I would add a VGA output to plot the live price and P&L on a monitor.