# Team 9 RISC-V CPU

## Overview

A 5-stage pipelined RISC-V CPU (RV32I + M) written in SystemVerilog and verified with Verilator and GoogleTest.

**Features on `main`**
- Full RV32I base instruction set
- 5-stage pipeline with forwarding, stalls and flushes
- 2-bit branch predictor with a branch target buffer
- L1 data cache, L1 instruction cache and L2 cache
- M extension (`mul`, `div`, `rem`)
- TinyML: a custom `mac4` instruction for INT8 neural network inference

**On separate branches:** FPGA build and HFT tick-to-trade engine (see [FPGA](#fpga) and [HFT Engine](#hft-engine)).

**Results:** all 18 CPU tests pass on `main`. The branch predictor cuts `pdf` cycles by 15.9%, and `mac4` makes digit recognition 24x faster.

## Team Contributions

| Feature | Branch | Main author | Helped |
|---|---|---|---|
| Single cycle CPU | [`single-cycle`](https://github.com/kushparikhh/risc-v-team9/tree/single-cycle) | Kush, Junhao | Kekeli, Paul |
| Full RV32I instruction set | [`single-cycle`](https://github.com/kushparikhh/risc-v-team9/tree/single-cycle) | Kush | |
| Pipeline (forwarding, stalls, flushes) | [`pipeline`](https://github.com/kushparikhh/risc-v-team9/tree/pipeline) | Kekeli | |
| Branch predictor | [`branch-predictor`](https://github.com/kushparikhh/risc-v-team9/tree/branch-predictor) | Kush | |
| Data cache | [`data-cache`](https://github.com/kushparikhh/risc-v-team9/tree/data-cache) | Paul | Junhao |
| Instruction cache | [`icache`](https://github.com/kushparikhh/risc-v-team9/tree/icache) | Junhao | |
| L2 cache | [`l2-cache`](https://github.com/kushparikhh/risc-v-team9/tree/l2-cache) | Paul | |
| M extension | [`m-extension`](https://github.com/kushparikhh/risc-v-team9/tree/m-extension) | Paul | |
| TinyML + `mac4` | [`tinyml`](https://github.com/kushparikhh/risc-v-team9/tree/tinyml) | Kush, Junhao | |
| HFT engine | [`hft-engine`](https://github.com/kushparikhh/risc-v-team9/tree/hft-engine) | Kekeli | |
| FPGA | [`fpga`](https://github.com/kushparikhh/risc-v-team9/tree/fpga) | Kekeli | |

Personal statements: [Kush](statements/kush.md), [Kekeli](statements/kekeli.md), [Paul](statements/paul.md), [Junhao](statements/junhao.md)

## Quick Start

Requires Verilator, GTKWave and `riscv64-unknown-elf-gcc`. All commands are run from `tb/`.

```bash
git clone https://github.com/kushparikhh/risc-v-team9.git
cd risc-v-team9/tb
```

Run all tests:
```bash
./run_all.sh
```

pdf on Vbuddy (swap `gaussian` for `noisy` or `triangle`):
```bash
cp reference/pdf.hex program.hex
cp reference/gaussian.mem data.hex
./doit.sh vbuddy/top-pdf_tb.cpp
```

F1 lights on Vbuddy:
```bash
./assemble.sh f1/f1.s
./doit.sh vbuddy/top-f1_tb.cpp
```

TinyML demo on Vbuddy:
```bash
./assemble.sh asm/14_tinyml.s
cp reference/tinyml.mem data.hex
./doit.sh vbuddy/top-tinyml_tb.cpp
```

The Vbuddy programs overwrite `program.hex`, so run `git restore program.hex` before running the tests again.

Videos of pdf (all three data sets) and F1 running on Vbuddy: [watch here](docs/single_cycle.md#vbuddy)

## Single Cycle CPU

We first built a single cycle RV32I CPU following the Harris & Harris datapath, then extended it to the full RV32I instruction set. It passes all 11 CPU tests and 7 unit testbenches, and runs the reference `pdf` program (all three data sets) and our F1 lights program on Vbuddy.

Full write-up, videos and test details: [Single Cycle details](docs/single_cycle.md)

## Pipelined CPU

To implement the pipelined CPU we split the single cycle datapath into the five classic stages: Fetch, Decode, Execute, Memory and Writeback, allowing up to 5 instructions to be in the pipeline at once. Data hazards are resolved using forwarding, load-use hazards using a one-cycle stall and control hazards by flushing the two wrong-path instructions after a taken branch or jump. It passes all 11 CPU tests and all 8 unit testbenches (including a new hazard unit testbench), and runs `pdf` and our F1 lights program unchanged. On `pdf` it takes 187,448 cycles (CPI 1.50), with the extra cycles coming from load-use stalls and taken branches.

Full write-up: [Pipeline details](docs/pipeline.md)

## Branch Predictor

We added a 16 entry branch target buffer with a 2-bit saturating counter per entry. It predicts branches in Fetch and is corrected in Execute, so a correctly predicted taken branch costs no cycles instead of 2. On the final CPU it reduces the `pdf` cycle count from 199,235 to 167,505 (15.9% fewer, a 1.19x speed-up).

Full write-up, FSM diagrams and waveforms: [2-bit Branch Predictor details](docs/2_bit_branch_predictor.md)

## Caches

### L1 Data Cache

We placed a 4 KB, 2-way set associative data cache (128 sets of 16 byte blocks) between the Memory stage and data memory. It uses write-through stores and least recently used replacement. A hit returns data in the same cycle. On a miss, the cache fetches the whole block while the entire pipeline is frozen: all pipeline registers hold, flushes are blocked so a taken branch is not lost, and the branch predictor only updates once per branch. It passes 12 unit tests and `12_cache.s`, which tests a miss, a hit, and forwarding and branching during a stall. On `pdf` the cycle count rises from 155,718 to 161,598, because the simulated memory already responds in one cycle, so misses can only add cycles.

Full write-up and waveforms: [L1 Data Cache details](docs/L1_data_cache.md)

### L1 Instruction Cache

We added a 1 KB, 2-way set associative instruction cache (32 sets of 4 instruction blocks) in front of the instruction memory, with least recently used replacement. A miss is handled by a two-state FSM that reads the block one word at a time, taking 5 cycles. It reuses the data cache's stall signal, so the hazard unit and pipeline registers needed no changes. It passes 7 unit tests and `15_icache.s`, which forces an eviction by placing three functions in the same set, and all 18 CPU tests still pass. On `pdf` it adds 45 cycles (9 cold misses x 5 cycles), for the same reason as the data cache.

Full write-up: [L1 Instruction Cache details](docs/L1_instruction_cache.md)

### L2 Cache

We added an 8 KB, 4-way set associative L2 cache (128 sets of 16 byte blocks) between the L1 data cache and data memory. Like the L1, it uses write-through stores and doesn't allocate on a store miss, but it chooses which way to replace with tree-based pseudo-LRU (3 bits per set). To connect it, the L1 was given a request/ready handshake with the memory below it, so it only saves each word of a block when the L2 says it is ready. The pipeline needed no changes, because the L1 keeps `CacheStall` high until its block arrives. A load now waits 0 cycles on an L1 hit, 6 cycles on an L1 miss that hits in the L2, and 12 cycles when both miss. It passes 9 unit tests, covering 4-way associativity, pseudo-LRU eviction and byte and half-word stores, and all existing unit and CPU tests still pass. On `pdf` the final CPU takes 167,505 cycles compared with 161,643 with only the L1 caches, because data memory already answers immediately in simulation, so an L2 miss only adds cycles.

Full write-up: [L2 Cache details](docs/L2_data_cache.md)


## M Extension

The RV32M extension adds all eight multiplication, division and remainder instructions to our processor: `mul`, `mulh`, `mulhsu`, `mulhu`, `div`, `divu`, `rem` and `remu`. The ALU supports signed and unsigned arithmetic, including the upper 32 bits of 64-bit multiplication results, division by zero and signed overflow. The control unit was updated to decode these instructions, with `ALUControl` expanded from 4 to 5 bits.

The extension was integrated into the five-stage pipeline using the existing forwarding and writeback paths, without additional pipeline stages. ALU and control-unit tests verify the arithmetic operations and decoding, while `13_m_extension.s` tests all eight instructions on the full CPU. All eight checks pass, producing the expected result of `a0 = 255`.

Full write-up and test details: [M Extension details](https://github.com/kushparikhh/risc-v-team9/blob/main/docs/m_extension.md)



## TinyML Digit Classifier

We ran a 64-16-10 neural network for handwritten digit recognition on our CPU. It was trained in Python on the scikit-learn 8x8 digits dataset and quantised to INT8 with no loss in accuracy (95.8%). A custom R-type instruction, `mac4`, computes four signed 8-bit multiplies and their sum in one cycle, and an assembly inference program classifies 9 of 10 test images exactly as the Python model does, with a live demo on the Vbuddy. Compared with the same program using only RV32I instructions, `mac4` reduces inference from 767,685 to 31,993 cycles (24.0x faster).

Full write-up and demo video: [Tinyml details](docs/tinyml.md)

## FPGA

The pipelined CPU was run on a Digilent Basys 3 (Artix-7) board, built with Vivado at 25 MHz. To demonstrate it, we implemented an F1 reaction time game: the CPU lights the LEDs one by one, turns them all off after a random delay, and the 7-segment display shows the player's reaction time in milliseconds.

Full write-up and demo video: [FPGA details](docs/fpga.md)

## HFT Engine

We built a tick-to-trade system on top of the FPGA branch where a simulated exchange feeds prices to the CPU through a memory-mapped peripheral at `0xFFFF0000`. The same mean-reversion strategy runs both as RISC-V software (`trader.s`) and as a dedicated hardware trade engine. Although both make identical trades on every tick, the hardware reacts in 1 cycle against 12 to 17 cycles (median 15) for the software. A P&L tracker was added to show the effectiveness of the strategy on a random-walk market vs a mean-reverting market model. In conclusion, we found that it breaks even on the random walk and makes a steady profit when the market mean-reverts. The whole system runs on the Basys 3, with switches selecting what the display shows.

Full write-up and demo video: [HFT Engine details](docs/hft_engine.md)

## Performance Comparison

We ran the same reference program on each version of the CPU and counted clock cycles. The program is `tb/asm/5_pdf.s` with `reference/gaussian.mem`, and we count cycles from the end of reset until `a0` first equals 15363 (the final sum of the PDF). The program and data are identical on every branch, so only the hardware changes between rows.

| CPU version | Commit | Cycles | CPI | vs single-cycle |
|---|---|---:|---:|---:|
| Single-cycle | [08aa5a5](https://github.com/kushparikhh/risc-v-team9/commit/08aa5a5f74c36352f88f328935434bbdece8d87b) | 124,708 | 1.00 | 1.00x |
| Pipeline, no branch predictor | [996c050](https://github.com/kushparikhh/risc-v-team9/commit/996c050fdccbecdb330976ae2aa1cd0ec89f6093) | 187,448 | 1.50 | 1.50x |
| Pipeline + 2-bit branch predictor | [404c15d](https://github.com/kushparikhh/risc-v-team9/commit/404c15dfb07f67cae91dcded1e06b678aeabb826) | 155,718 | 1.25 | 1.25x |
| + L1 data cache | [d16f639](https://github.com/kushparikhh/risc-v-team9/commit/d16f63987653e504807cd65ed2c5c1cbc003b609) | 161,598 | 1.30 | 1.30x |
| + L1 instruction cache | [ff4568f](https://github.com/kushparikhh/risc-v-team9/commit/ff4568fc2e2478b561e8d3f34dabfb09286f0ad6) | 161,643 | 1.30 | 1.30x |
| Final `main` (L1 I/D + L2, predictor on) | [8ddc8b4](https://github.com/kushparikhh/risc-v-team9/commit/8ddc8b4e60b1cc178dbb14ff53b4ccbd7c1d1c50) | 167,505 | 1.34 | 1.34x |
| Final `main`, predictor disabled | [8ddc8b4](https://github.com/kushparikhh/risc-v-team9/commit/8ddc8b4e60b1cc178dbb14ff53b4ccbd7c1d1c50) | 199,235 | 1.60 | 1.60x |

The single-cycle CPU completes one instruction every cycle, so its cycle count is also the number of instructions executed (124,708). We use this instruction count to work out the CPI of every other version (CPI = cycles / 124,708).

| TinyML inference (10 images) | Commit | `mac4` | RV32I software multiply | Speed-up |
|---|---|---:|---:|---:|
| `tinyml` branch (no caches) | [17e7f7f](https://github.com/kushparikhh/risc-v-team9/commit/17e7f7f02c51cc8c23884cc49fd4ecd1464307d1) | 31,993 | 767,685 | 24.0x |
| Final `main` | [8ddc8b4](https://github.com/kushparikhh/risc-v-team9/commit/8ddc8b4e60b1cc178dbb14ff53b4ccbd7c1d1c50) | 32,836 | 768,558 | 23.4x |

### What the numbers show

The pipeline needs more cycles than the single-cycle CPU (CPI 1.50) because every taken branch or jump flushes the wrongly fetched instructions and every load-use hazard inserts a stall. In real hardware the pipeline would still be faster, because each stage does roughly a fifth of the work and the clock period can be much shorter, but our results come from Verilator simulation, so we can only compare cycle counts and not execution time. The 2-bit branch predictor removes most of the flushes on the PDF loops, cutting cycles by 16.9% on the plain pipeline (1.20x) and by 15.9% on the final CPU (1.19x). The caches add cycles here because the simulated main memory already answers in a single cycle, so a cache can never be faster than memory and each miss only adds stall cycles; the L2 adds a further lookup on every L1 miss. With a realistic, slow main memory the caches would be expected to reduce total time instead. Finally, the custom `mac4` instruction performs four signed 8-bit multiplies and adds in one instruction, which makes TinyML inference about 23 to 24 times faster than the same network written with RV32I shifts and adds.

### How we measured

- Each row was built from the listed commit with `./doit.sh` (Verilator) using a cycle counting test like `TestPdfCycles` in `tb/tests/verify.cpp`.
- The "predictor disabled" row uses `main` with the branch predictor's update disabled (`update_en` tied to 0), so the counters never leave their reset state and the predictor never redirects fetch.
- TinyML rows use `TestTinyMLCycles` (`14_tinyml.s`) and `TestTinyMLSoftCycles` (`16_tinyml_soft.s`), counting until `a0` equals 9 (9 of 10 digits correct).
- All counts are cycles in simulation, not wall-clock time.

## AI Use

**Kush:** I used Claude as a learning aid and assistant. I wrote, tested and checked all of the code myself before committing it. I used it to:
- Teach me RISC-V assembly and hardware theory, and help debug build and test errors
- Draft some test programs (hazard tests 9 to 11) as I was unsure about assembly at first
- Guide me through Git commands and resolving merge conflicts
- Help measure cycle counts for the performance comparison and TinyML benchmark
- Draft diagrams for the docs, guide me through what to cover, and help me connect how each part of the CPU fits together
- Build the progress tracker and draft parts of the README (docs section)

**Junhao:** I made sure I understood and tested everything that was created before committing it. I used it to:
- Guide me through Git a lot, including creating and switching branches, merging, pulling and rebasing when pushes were rejected, and recovering lost commits
- Explain the brief, the lecture material and RISC-V concepts
- Help with writing and debugging my SystemVerilog and tests
- Help draft my documentation and personal statement

**Paul:** I mainly used AI as a learning assistant. I wrote the code myself and used AI for guidance whenever I got stuck, ensuring that I understood everything before making commits. Specifically, I used it to:
- Explain RISC-V architecture, SystemVerilog, cache memory, replacement policies and the M extension, particularly when learning concepts I hadn't come across before
- Help write, understand and debug my SystemVerilog modules and C++ testbenches, especially for the L1 and L2 caches
- Help diagnose compilation errors and failed tests
- Help structure, draft and refine my technical documentation and personal statement, while checking the descriptions against the actual implementation
- Guide me through Git commands

**Kekeli:** I primarily used AI as a guide and learning aid throughout the project, working through parts where I got stuck one step at a time and making sure I understood every file before committing it. I used it to:
- Guide me through Git commands, including branches, rebasing when pushes were rejected and keeping my Windows and WSL copies in sync for the HFT Engine.
- Explain pipelining and hazards, FPGA concepts (clock generation, synchronisers, timing constraints, resource usage) and memory-mapped I/O.
- Draft assembly programs and ensure I considered all edge cases when writing C++ testbenches for different branches.
- Help debug Verilator lint errors, failing tests and Vivado synthesis and timing warnings
- Help structure my documentation for different branches.