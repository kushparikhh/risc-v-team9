# 5. Pipelined CPU
Branch: [`pipeline`](https://github.com/kushparikhh/risc-v-team9/tree/pipeline) (final commit [`996c050`](https://github.com/kushparikhh/risc-v-team9/commit/996c050)), merged into `main`.

To implement the pipelined CPU I split the single cycle datapath into the five classic stages: Fetch, Decode, Execute, Memory and Writeback, allowing up to 5 instructions to be in the pipeline at once. The design follows the pipelined datapath from the Harris & Harris lecture slides. Data hazards are resolved using forwarding, load-use hazards using a one-cycle stall and control hazards by flushing the two wrong-path instructions after a taken branch or jump. It passes all 11 CPU tests and all 8 unit testbenches (including a new hazard unit testbench), and runs `pdf` and our F1 lights program unchanged.

<img width="1993" height="1111" alt="Pipeline with Hazard Unit" src="https://github.com/user-attachments/assets/7fe65be7-e833-428e-ad06-ca77b78ad65a" />


Above is the base datapath with forwarding, from the Harris & Harris textbook. Compared to this figure, I added the load-use stall and branch flush (`StallF`, `StallD`, `FlushD`, `FlushE` on the PC and pipeline registers) and the `ForwardDataM` mux in Memory. Our design also keeps the single cycle CPU's additions: `jalr` (`ALUResultE & ~1` into the PC mux), `lui` through `ResultSrc = 11` and the `ALUSrcA` mux for `auipc`.

### Pipeline structure

Each signal has a suffix for the stage it belongs to (e.g. `InstrD`, `RdE`, `ALUResultM`) and each pipeline register is its own module, allowing each one to be tested before `top.sv` was wired up. Below is a table detailing what happens at each stage:

| Stage | What happens | Pipeline register after it |
|---|---|---|
| **Fetch** | Read the instruction at `PCF` | `if_id_reg` (enable = `~StallD`, clear = `FlushD`) |
| **Decode** | Control unit, register file read, immediate extension | `id_ex_reg` (clear = `FlushE`) |
| **Execute** | Forwarding muxes, ALU, branch decision, branch target | `ex_mem_reg` |
| **Memory** | Load or store | `mem_wb_reg` |
| **Writeback** | Select the result and write it to `rd` | none |

Control signals travel down the pipeline with the data, so each instruction is decoded once in Decode and carries its own `RegWrite`, `MemWrite`, `ResultSrc` and so on.

### Changes from the single cycle design

In order for our pipeline to work, we had to make some key changes to the Single Cycle CPU version. Some of these changes are detailed below with explanations of why theu were made:

- **Register file writes on the falling edge instead of the rising edge**: the result is written at the falling edge (halfway through the cycle), so the instruction in Decode reads the new value in the second half so a Writeback to Decode dependency needs no forwarding."
- **`pc_top` only handles Fetch**: the next PC is `PCPlus4F`, or `PCTargetE` / `ALUResultE & ~1` when Execute resolves a taken branch or jump. I also added a `StallF` enable to hold the PC during a load-use stall.
- **Branch decision moved to Execute**: the control unit now outputs `Branch`, `Jump` and `Jalr` instead of `PCSrc`. `BranchTakenE` is worked out in Execute from `funct3E` and `ZeroE`, reusing the same ALU comparisons as the single cycle CPU (`sub` for `beq`/`bne`, `slt`/`sltu` for the rest).
- **`ForwardDataM` mux**: our `lui` writes `ImmExt` through `ResultSrc = 11` rather than through the ALU, so forwarding `ALUResultM` would give the wrong value to an instruction that uses a `lui` result straight away. A small mux in Memory picks the correct value using `ResultSrcM`. `jal` and `jalr` don't need it, because a taken jump flushes the two instructions behind it, so its result is always read from the register file.

### Forwarding, stalls and flushes

All hazard detection occurs in `hazard_unit.sv`. The table below shows each hazard the `hazard_unit.sv` file handles and its cost:

| Hazard | Detected when | Action | Cost |
|---|---|---|---|
| Result needed from Memory | `Rs1E`/`Rs2E == RdM`, `RegWriteM`, `RdM != 0` | `ForwardAE`/`ForwardBE = 10` | 0 cycles |
| Result needed from Writeback | `Rs1E`/`Rs2E == RdW`, `RegWriteW`, `RdW != 0` | `ForwardAE`/`ForwardBE = 01` | 0 cycles |
| Load-use | load in Execute, `RdE != 0`, `RdE == Rs1D` or `Rs2D` | `StallF`, `StallD`, `FlushE` | 1 cycle |
| Taken branch or jump | `PCSrcE != 00` | `FlushD`, `FlushE` | 2 cycles |

Memory is checked before Writeback as it holds the newer value, `x0` is never forwarded, and `FlushE` is set by both a load-use stall and a taken branch since both need a bubble in Execute.

### Development

The development of the pipeline was mostly done incrementally, first making smaller changes to individual files such as making `reg_file.sv` write on the falling edge, then moving on to writing the individual `.sv` files for the pipeline registers, before wiring it all together in the top file. Some key commits can be seen below:

1. [`18a29d4`](https://github.com/kushparikhh/risc-v-team9/commit/18a29d4) changed the register file to write on the falling edge.
2. [`4c10713`](https://github.com/kushparikhh/risc-v-team9/commit/4c10713) reduced `pc_top` to the Fetch stage and took the branch decision out of the control unit.
3. [`d88ba32`](https://github.com/kushparikhh/risc-v-team9/commit/d88ba32), [`c4f0845`](https://github.com/kushparikhh/risc-v-team9/commit/c4f0845) and [`8353534`](https://github.com/kushparikhh/risc-v-team9/commit/8353534) added the four pipeline registers.
4. [`83aa43d`](https://github.com/kushparikhh/risc-v-team9/commit/83aa43d) wired the five stages together in `top.sv`, with no hazard handling yet.
5. [`ceff5c1`](https://github.com/kushparikhh/risc-v-team9/commit/ceff5c1) and [`996c050`](https://github.com/kushparikhh/risc-v-team9/commit/996c050) added the hazard unit and its testbench, wired it into `top.sv`, and updated the control unit and PC testbenches for their new ports.

The hazard unit was later extended by Junhao to freeze the whole pipeline on a cache miss ([`5a52c1f`](https://github.com/kushparikhh/risc-v-team9/commit/5a52c1f)).

### Testing

- **`hazard_unit_tb`** (new, 10 tests): no hazard, forwarding from Memory, forwarding from Writeback, Memory taking priority over Writeback, no forwarding when `RegWrite` is 0, never forwarding `x0`, a load-use stall, no stall for a non-load, no stall for a load to `x0`, and the branch flush.
- **`pc_top_tb`** (updated, 7 tests): includes `StallHoldsPcTest` and `ResetDuringStallTest` (reset takes priority over a stall).
- **`control_unit_tb`** (updated, 9 tests) for the new `Branch`/`Jump`/`Jalr` outputs.

All 11 CPU tests pass. Tests 9 to 11 were written on the single cycle CPU, where they pass trivially, so that each hazard mechanism had a ready made test:

| # | Program | Mechanism | Expected `a0` |
|---|---|---|---|
| 9 | `9_forwarding` | Memory and Writeback forwarding, `x0` never forwarded | 30 |
| 10 | `10_load_use` | One cycle stall, then forwarding | 38 |
| 11 | `11_flush` | Flushing after a taken `beq`, `jal` and `jalr` | 31 |

### F1 and pdf

`tb/f1/f1.s` runs unchanged on the pipeline: `a0` steps through 1, 3, 7 ... 255, holds, turns off and repeats. Its `delay` subroutine is called with `jal` and `ret`, so every light change also exercises the jump flush. `pdf` gives `a0 = 15363`, the same as the single cycle CPU.

### Performance

On `pdf` it takes 187,448 cycles (CPI 1.50), with the extra cycles coming from load-use stalls and taken branches. Against the 124,708 cycles of the single cycle CPU, the difference is exactly: 30,981 load-use stalls (1 cycle each) and 15,879 taken branches and jumps (2 cycles each), plus 1 cycle to fill the pipeline. The pipeline needs more cycles, but each cycle only covers one stage, so the clock period can be much shorter. The taken branches are what the branch predictor then targets. Cycle counts for every version are in the [Performance Comparison](../README.md#performance-comparison).

### Issues encountered

- **Wiring errors caught by lint**: Initially, the hazard unit tests passed but the CPU tests failed. This occurred because the hazard unit had never been instantiated in `top.sv`, leaving the forwarding selects undriven. Additionally, the `WriteDataE` assignment had been accidentally commented out, so stores could write stale data. `verilator -Wall` flagged both, and since then I run lint before every commit.
- **Load-use stall did not flush Execute**: `FlushE` was only driven by `PCSrcE`, so during a stall the dependent instruction executed twice. This didn't appear whenever the second execution simply overwrote the first and was only caught by a test where the instruction reads its own destination (`lw t2; addi t2, t2, 1`). Adding `lwStall` to `FlushE` fixed it.
- **Testbenches no longer compiling**: After moving the branch decision to Execute, the ports of `control_unit` and `pc_top` changed, meaning I had to rewrite both testbenches for the new interfaces in order to still test those blocks.
- **`lui` results forwarded incorrectly**: Since `lui` writes `ImmExt` rather than an ALU result, forwarding `ALUResultM` gave the wrong value to an instruction using it straight away. To fix this, I added the `ForwardDataM` mux to select the correct value in Memory.
