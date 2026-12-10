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

**On separate branches:** HFT tick-to-trade engine and FPGA build (see [HFT Engine and FPGA](#hft-engine-and-fpga)).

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

Full write-up, videos and test details: [docs/single_cycle.md](docs/single_cycle.md)

## Pipelined CPU

TODO (Kekeli)

## Branch Predictor

We added a 16 entry branch target buffer with a 2-bit saturating counter per entry. It predicts branches in Fetch and is corrected in Execute, so a correctly predicted taken branch costs no cycles instead of 2. On the final CPU it reduces the `pdf` cycle count from 199,235 to 167,505 (15.9% fewer, a 1.19x speed-up).

Full write-up, FSM diagrams and waveforms: [docs/2_bit_branch_predictor.md](docs/2_bit_branch_predictor.md)

## Caches

TODO (Paul, Junhao): data cache, instruction cache, L2

## M Extension

TODO (Paul)

## TinyML Digit Classifier

We ran a 64-16-10 neural network for handwritten digit recognition on our CPU. It was trained in Python on the scikit-learn 8x8 digits dataset and quantised to INT8 with no loss in accuracy (95.8%). A custom R-type instruction, `mac4`, computes four signed 8-bit multiplies and their sum in one cycle, and an assembly inference program classifies 9 of 10 test images exactly as the Python model does, with a live demo on the Vbuddy. Compared with the same program using only RV32I instructions, `mac4` reduces inference from 767,685 to 31,993 cycles (24.0x faster).

Full write-up and demo video: [docs/tinyml.md](docs/tinyml.md)

## HFT Engine and FPGA

TODO (Kekeli): 2-3 lines + link to the `hft-engine` branch README

## Testing

TODO

## Performance Comparison

TODO

## AI Use

TODO
