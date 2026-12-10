# Team 9 RISC-V CPU

## 1. Overview
A 5-stage pipelined RISC-V CPU (RV32I + M) written in SystemVerilog and verified with Verilator and GoogleTest.

**Features on main**
- Full RV32I base instruction set
- 5-stage pipeline with forwarding, stalls and flushes
- 2-bit branch predictor with BTB
- L1 data cache, L1 instruction cache and L2 cache
- M extension (mul/div/rem)
- TinyML: custom MAC4 instruction for INT8 neural network inference

**On separate branches:** HFT tick-to-trade engine and FPGA implementation (see [Section 10](#10-hft-engine-and-fpga-separate-branches))

**Results:** all 18 CPU tests pass on main, the branch predictor cuts pdf cycles by 16.9%, and MAC4 makes digit recognition 24x faster.
## 2. Team and Contributions
| Member | Main work | Branches |
|---|---|---|
| Kush | | |
| Kekeli | | |
| Paul | | |
| Junhao | | |

## 3. Quick Start
Requires Verilator, GTKWave and riscv64-unknown-elf-gcc. All commands are run from `tb/`.

```bash
git clone https://github.com/kushparikhh/risc-v-team9.git
cd risc-v-team9/tb
```
### Run all tests
```bash
./run_all.sh
```
### Run pdf on Vbuddy
```bash
cp reference/pdf.hex program.hex
cp reference/gaussian.mem data.hex
./doit.sh vbuddy/top-pdf_tb.cpp
```
### Run F1 on Vbuddy
```bash
./assemble.sh f1/f1.s
./doit.sh vbuddy/top-f1_tb.cpp
```
### Run TinyML demo
```bash
./assemble.sh asm/14_tinyml.s
cp reference/tinyml.mem data.hex
./doit.sh vbuddy/top-tinyml_tb.cpp
```

### HFT Engine and FPGA implementation
KEKELI TO DO 

## 4. Single-Cycle CPU (v1)
Branch: [`single-cycle`](https://github.com/kushparikhh/risc-v-team9/tree/single-cycle), tagged [`v1-single-cycle`](https://github.com/kushparikhh/risc-v-team9/releases/tag/v1-single-cycle) (commit [`f3f081c`](https://github.com/kushparikhh/risc-v-team9/commit/f3f081c)).

The single cycle CPU runs every RV32I instruction in one clock cycle. It passes all 11 CPU test programs and all 7 unit testbenches, runs the reference `pdf` program on all three data sets on Vbuddy, and runs our F1 start lights program on Vbuddy.

### Datapath

The design uses a single flat `top.sv` that follows the single cycle datapath from the Harris & Harris lecture slides. Every signal in the file has the same name as on the slide (`PC`, `Instr`, `ImmExt`, `SrcA`, `SrcB`, `ALUResult`, `ReadData`, `Result`). This made debugging more straightforward, since the GTKWave waveforms could be compared directly against the diagram signal by signal.

The blocks are listed below in the order an instruction passes through them:

- **Program counter (`pc_top`, `pc_reg`)**: resets to `0xBFC00000`. A 3 to 1 multiplexer selects the next PC using `PCSrc`: `00` gives `PC + 4`, `01` gives `PC + ImmExt` (branches and `jal`), and `10` gives `ALUResult & ~1` (`jalr`, with bit 0 cleared as required by the specification).
- **Instruction memory (`imem`)**: 4 KB, byte addressed, initialised from `program.hex`. The base address `0xBFC00000` is subtracted from the PC and four bytes are concatenated in little endian order to form the instruction.
- **Control unit**: a main decoder uses the opcode to set `RegWrite`, `ImmSrc`, `ALUSrcA`, `ALUSrcB`, `MemWrite`, `ResultSrc` and an internal `ALUOp`. An ALU decoder then uses `ALUOp`, `funct3` and `funct7[5]` to generate `ALUControl`. A final block determines `PCSrc` from `Branch`, `Jump`, `funct3` and the ALU `Zero` flag.
- **Register file**: 32 x 32 bit, with two combinational read ports (`rs1`, `rs2`) and one write port. Writes occur on the negative clock edge, and writes to `x0` are ignored. `a0` (`x10`) is connected to the top level output.
- **Sign extension (`extend`)**: generates the immediate for all five formats (I, S, B, J, U) according to `ImmSrc`.
- **ALU source multiplexers**: `SrcA` selects between `rs1` and the PC (for `auipc`). `SrcB` selects between `rs2` and `ImmExt`.
- **ALU**: supports `add`, `sub`, `and`, `or`, `xor`, `sll`, `srl`, `sra`, `slt` and `sltu`, and outputs `Zero = (ALUResult == 0)`.
- **Data memory (`data_mem`)**: 128 KB (`0x00000` to `0x1FFFF`), byte addressed, little endian. `data.hex` is loaded at `0x10000`, as specified in the memory map of the brief. Reads are combinational and use `funct3` to select byte, half word or word access with sign or zero extension. Writes occur on the rising clock edge.
- **Result multiplexer**: `ResultSrc` selects the value written back to `rd`: `00` ALU result, `01` memory data, `10` `PC + 4` (for `jal`/`jalr`), `11` `ImmExt` (for `lui`).

### Instruction flow by type

| Type | Instructions | `ImmSrc` | ALU inputs | Written to `rd` | Next PC |
|---|---|---|---|---|---|
| R | `add sub and or xor sll srl sra slt sltu` | - | `rs1`, `rs2` | ALU result | `PC + 4` |
| I (ALU) | `addi andi ori xori slli srli srai slti sltiu` | I | `rs1`, imm | ALU result | `PC + 4` |
| Load | `lb lh lw lbu lhu` | I | `rs1`, imm (address) | Memory data | `PC + 4` |
| Store | `sb sh sw` | S | `rs1`, imm (address) | None (`rs2` written to memory) | `PC + 4` |
| Branch | `beq bne blt bge bltu bgeu` | B | `rs1`, `rs2` (comparison) | None | `PC + imm` if taken |
| `jal` | | J | - | `PC + 4` | `PC + imm` |
| `jalr` | | I | `rs1`, imm | `PC + 4` | `(rs1 + imm) & ~1` |
| `lui` | | U | - | imm | `PC + 4` |
| `auipc` | | U | PC, imm | ALU result | `PC + 4` |

Branch comparisons reuse the ALU rather than a separate comparator. `beq` and `bne` perform a `sub` and are taken when `Zero` is 1 or 0 respectively. `blt` and `bge` perform an `slt`, while `bltu` and `bgeu` perform an `sltu`. Since `slt` returns 1 when `rs1 < rs2`, a non-zero result means `blt` is taken (`Zero = 0`), and a zero result means `bge` is taken (`Zero = 1`). As a result, the four additional branches required changes to the control unit only, with no new hardware.

To distinguish `sub` from `add`, the ALU decoder checks both `funct7[5]` and `op[5]`. Since `op[5]` is only set for R-type instructions, an `addi` with a negative immediate (where bit 30 is set) is not incorrectly decoded as a `sub`.

### Development towards the full RV32I

The design was extended incrementally, with a test added at each stage, so that the most recent working state was always known:

1. [`c08a8dd`](https://github.com/kushparikhh/risc-v-team9/commit/c08a8dd) extended the ALU to all 10 operations, followed by its unit tests in [`8daf490`](https://github.com/kushparikhh/risc-v-team9/commit/8daf490).
2. [`709ab61`](https://github.com/kushparikhh/risc-v-team9/commit/709ab61) set up the coursework test harness (`tb/asm`, `reference`, `verify.cpp`, `doit.sh`, `assemble.sh`).
3. [`fb78477`](https://github.com/kushparikhh/risc-v-team9/commit/fb78477) began `top.sv`. After Junhao added the back half, [`8d8208d`](https://github.com/kushparikhh/risc-v-team9/commit/8d8208d) resolved the merge and the first 5 CPU tests passed.
4. Unit tests were written for every block: [`6460235`](https://github.com/kushparikhh/risc-v-team9/commit/6460235) instruction memory, [`20023b0`](https://github.com/kushparikhh/risc-v-team9/commit/20023b0) program counter, [`9fd91a0`](https://github.com/kushparikhh/risc-v-team9/commit/9fd91a0) control unit, as well as the register file, data memory, multiplexer and ALU.
5. [`6f0e311`](https://github.com/kushparikhh/risc-v-team9/commit/6f0e311) added `blt`, `bge`, `bltu` and `bgeu`.
6. [`eb36371`](https://github.com/kushparikhh/risc-v-team9/commit/eb36371) added `lb`, `lh`, `lhu` and `sh`.
7. [`378ef87`](https://github.com/kushparikhh/risc-v-team9/commit/378ef87) added `auipc` by introducing `ALUSrcA`, allowing the PC to be used as an ALU input (`ALUSrc` was renamed to `ALUSrcB`).
8. [`f3f081c`](https://github.com/kushparikhh/risc-v-team9/commit/f3f081c) added hazard tests 9 to 11, completing the single cycle version.

### Testing

`tb/run_all.sh` ([`59f9258`](https://github.com/kushparikhh/risc-v-team9/commit/59f9258)) runs every unit testbench followed by `verify.cpp`, and reports either `ALL TESTS PASSED` or the number of failing test files. I also modified `doit.sh` to return a failure code, as failing tests were previously easy to overlook in the output.

Unit tests (`tb/unit/`): `alu_tb`, `control_unit_tb`, `data_mem_tb`, `imem_tb`, `mux_tb`, `pc_top_tb` and `reg_file_tb`. All pass.

CPU tests (`tb/tests/verify.cpp`), where each program leaves its result in `a0`:

| # | Program | Purpose | Expected `a0` |
|---|---|---|---|
| 1 | `1_addi_bne` | `addi`, `bne` loop | 254 |
| 2 | `2_li_add` | `li`, `add` | 1000 |
| 3 | `3_lbu_sb` | Byte store and load | 300 |
| 4 | `4_jal_ret` | `jal`, `ret` (`jalr`) | 53 |
| 5 | `5_pdf` | Reference pdf program | 15363 |
| 6 | `6_branches` | All 6 branches, taken and not taken | 255 |
| 7 | `7_load_stores` | Every load and store width | 63 |
| 8 | `8_auipc` | `auipc` | 4100 |
| 9 | `9_forwarding` | Back to back dependencies, writes to `x0` | 30 |
| 10 | `10_load_use` | Use of a value immediately after a load | 38 |
| 11 | `11_flush` | Instructions following a taken branch or jump | 31 |

Tests 1 to 5 are provided in the brief, and I wrote tests 6 to 11. In tests 6 and 7, each check adds a different power of 2 to `a0`, so an incorrect result identifies exactly which check failed (for example, 251 instead of 255 indicates that check 3 failed).

Tests 9 to 11 contain no hazards on a single cycle CPU and therefore pass immediately. They were written deliberately before the pipeline was complete, to provide a ready made regression for forwarding, load-use stalls and flushing. Any of these handled incorrectly in the pipeline produces a different value in `a0`.

### Vbuddy

- **pdf**: [`90f48d3`](https://github.com/kushparikhh/risc-v-team9/commit/90f48d3) added `tb/vbuddy/top-pdf_tb.cpp`, which runs the reference program and plots the output on Vbuddy. It was run with `gaussian.mem`, `noisy.mem` and `triangle.mem`, and all three plots matched the expected distributions.
- **F1 lights**: [`3cc61ee`](https://github.com/kushparikhh/risc-v-team9/commit/3cc61ee) added `tb/f1/f1.s`, which turns on the 8 lights one at a time (`a0 = a0 * 2 + 1` until it reaches 255), pauses, turns them all off and repeats. A `delay` subroutine, called with `jal` and `ret`, holds each state long enough to be visible. The Vbuddy testbench was added in [`4d55c9b`](https://github.com/kushparikhh/risc-v-team9/commit/4d55c9b).

**pdf: gaussian** 

https://github.com/user-attachments/assets/32a45c73-c822-40e5-85d8-7aa51cece6ba

**noisy**


https://github.com/user-attachments/assets/68dfca37-d506-40fd-a4db-2d9cf82e0a73

**triangular**

https://github.com/user-attachments/assets/c71f9d73-9094-48ef-bf8c-42fc186c5239

**f1 lights**

https://github.com/user-attachments/assets/25d7481d-cebc-42e0-ae00-cf97d610d95f

### Issues encountered

- **Duplicate control unit after merging `top.sv`** ([`8d8208d`](https://github.com/kushparikhh/risc-v-team9/commit/8d8208d)): both my half and Junhao's half of `top.sv` contained a control unit instance, and my earlier placeholder assignments (`assign PC = 0`, `assign Instr = 0`, etc.) were still present, so several signals had multiple drivers. I removed the duplicate instance and the placeholders, and also removed my own next PC logic since Kekeli's `pc_top` already implemented it. After this the 5 provided tests passed.
- **Writes to `x0`** ([`439a1bc`](https://github.com/kushparikhh/risc-v-team9/commit/439a1bc)): the register file allowed `x0` to be written, although it must always read 0. This was fixed by only writing when `WE3` is high and the destination address is non-zero. Test 9 verifies this.
- **Zero flag only valid for `beq`/`bne`** ([`6f0e311`](https://github.com/kushparikhh/risc-v-team9/commit/6f0e311)): `EQ` was originally computed as `ALUop1 == ALUop2`, which is correct for `sub` but meaningless when the ALU performs `slt` for `blt`/`bge`. I changed it to `ALUout == 0`, so that it acts as a true zero flag for every operation.
- **`auipc` requiring the PC as an ALU input** ([`378ef87`](https://github.com/kushparikhh/risc-v-team9/commit/378ef87)): `SrcA` was fixed to `rs1`, so `PC + imm` could not be written to a register. I added the `ALUSrcA` multiplexer and control signal.
- **Missing newline at end of file** ([`c57782e`](https://github.com/kushparikhh/risc-v-team9/commit/c57782e) and others): Verilator reported an error for `.sv` files without a trailing newline, but `doit.sh` continued and ran the previous build in `obj_dir`, producing misleading results. Since then I always check the output for `%Error` first.
- **`program.hex` being overwritten**: running the Vbuddy programs replaces `program.hex` with a different program, which caused `imem_tb` to fail. `run_all.sh` now runs `git restore program.hex` before starting.
- **Verilator warnings** ([`90f48d3`](https://github.com/kushparikhh/risc-v-team9/commit/90f48d3)): the `-Wall` warnings (such as unused bits of `instr` in `extend.sv`) were fixed or suppressed so that genuine warnings are not lost.

## 5. Pipelined CPU
### Forwarding, stalls and flushes
### Hazard tests

## 6. Branch Predictor (2-bit + BTB)
Branch: [`branch-predictor`](https://github.com/kushparikhh/risc-v-team9/tree/branch-predictor) (final commit [`404c15d`](https://github.com/kushparikhh/risc-v-team9/commit/404c15d)), merged into `main` with the pipeline.

Designed, tested and integrated the branch predictor. It is a 16 entry branch target buffer (BTB) with a 2-bit saturating counter per entry. It predicts in Fetch and is corrected in Execute. On the reference `pdf` program it reduces the cycle count by 16.9% (a 1.20x speed-up).

### Why the pipeline needs a predictor?
In our pipeline a branch is only resolved in Execute, two stages after it is fetched. Without a predictor, Fetch always continues with `PC + 4`. Every taken branch is therefore discovered two cycles late, and the two instructions behind it in Fetch and Decode are flushed by the hazard unit (`FlushD` and `FlushE`). Each wrong path costs 2 cycles.

A predictor removes this penalty whenever it guesses correctly. Two things are needed in Fetch, before the instruction has even been decoded:

- a **direction**: will this branch be taken? This is given by the counter.
- a **target**: if it is taken, where does it go? The target (`PC + imm`) is normally only calculated in Execute, so it is stored in the BTB the first time the branch is resolved.

### 1-bit vs 2-bit predictors:
The simplest predictor stores one bit per branch: the outcome of the last time it executed. A 2-bit predictor stores a saturating counter, so a branch must go the unexpected way **twice in a row** before the prediction changes.

**1-bit predictor:** the prediction is whatever happened last time.

```mermaid
stateDiagram-v2
    direction LR
    NT: 0 Predict not taken
    T: 1 Predict taken
    NT --> NT: not taken
    NT --> T: taken
    T --> T: taken
    T --> NT: not taken
```

**2-bit saturating counter:** states `00` and `01` predict not taken, `10` and `11` predict taken. A taken branch increments the counter and a not taken branch decrements it, saturating at `00` and `11`. The prediction is simply bit 1 of the counter.

```mermaid
stateDiagram-v2
    direction LR
    SN: 00 Strongly not taken
    WN: 01 Weakly not taken
    WT: 10 Weakly taken
    ST: 11 Strongly taken
    SN --> SN: not taken
    SN --> WN: taken
    WN --> SN: not taken
    WN --> WT: taken
    WT --> WN: not taken
    WT --> ST: taken
    ST --> WT: not taken
    ST --> ST: taken
```

| State | Prediction | If taken | If not taken |
|---|---|---|---|
| `00` strongly not taken | Not taken | `01` | `00` |
| `01` weakly not taken | Not taken | `10` | `00` |
| `10` weakly taken | Taken | `11` | `01` |
| `11` strongly taken | Taken | `11` | `10` |

The extra state is a form of hysteresis. A single unusual outcome only moves a strong state to the weak state on the same side, so the prediction does not change.

### What causes mispredictions

**1. Loop exits and re-entries.** Consider a loop whose `bne` is taken N-1 times and then falls through once, and which is itself run many times (for example an inner loop).

- With a **1-bit** predictor, the exit is mispredicted (predicted taken, actually not taken). The bit is now 0, so when the loop is entered again, the first `bne` is also mispredicted (predicted not taken, actually taken). That is **two mispredictions per loop**.
- With a **2-bit** predictor, the counter is at `11` before the exit. The exit is still mispredicted, but it only moves the counter to `10`, which still predicts taken. When the loop is entered again the first `bne` is predicted correctly. That is **one misprediction per loop**.

For a loop of 10 iterations run 100 times, this is about 200 mispredictions with 1 bit and 100 with 2 bits, saving roughly 200 cycles at 2 cycles each.

**2. Alternating branches.** A branch that goes T, N, T, N, ... defeats both predictors. A 1-bit predictor always predicts the previous outcome, so it is wrong every time. A 2-bit counter that starts in a weak state also oscillates between `01` and `10` and is wrong every time, while one that starts in a strong state is wrong half the time. Patterns like this need a predictor with branch history (such as a correlating or perceptron predictor), which we decided not to implement.

**3. Cold BTB misses.** The first time a branch is fetched it has no valid BTB entry, so it is predicted not taken. If it is taken, this costs 2 cycles. After reset every counter is `01` (weakly not taken), so a single taken outcome moves it to `10` and the branch is predicted taken from its second execution onwards.

**4. Aliasing in the BTB index.** The BTB has 16 entries indexed by `PC[5:2]`, so any two branches whose addresses differ by a multiple of 64 bytes map to the same entry. The remaining bits `PC[31:6]` are stored as a tag. A hit requires the entry to be valid and the tag to match, so one branch is never redirected to another branch's target. However, the two branches still compete for the entry: each update overwrites the tag, so the other branch then misses and is predicted not taken. The counter is also not reset when the tag changes, so a newly installed branch inherits the previous branch's counter. In our test programs the branches are close together, so aliasing is rare, but in a larger program a bigger table would be needed.

**5. Jumps.** Only conditional branches update the predictor (`update_en` comes from `BranchE`). `jal` and `jalr` are not predicted, so they always redirect from Execute and cost 2 cycles.

### Design

`rtl/branch_predictor.sv` contains four arrays of 16 entries each: `valid`, `tag` (26 bits), `target` (32 bits) and `counter` (2 bits).

| Port | Stage | Purpose |
|---|---|---|
| `pc_f` | Fetch | PC of the instruction being fetched |
| `predict_taken` | Fetch | `valid && tag match && counter[1]` |
| `predict_target` | Fetch | Stored target for that entry |
| `update_en` | Execute | High when the instruction in Execute is a branch |
| `pc_e` | Execute | PC of the branch being resolved |
| `taken_e` | Execute | Actual outcome of the branch |
| `target_e` | Execute | Actual target (`PC + imm`) |

**Predict (Fetch).** The lookup is combinational. `PCF` is split into the index `PCF[5:2]` and the tag `PCF[31:6]`, and the prediction is available in the same cycle that the instruction is fetched. Bits `[1:0]` are not used, since instructions are word aligned.

**Update (Execute).** On the rising edge, if `update_en` is high, the entry at `PCE[5:2]` is marked valid, the tag and target are written, and the counter is incremented or decremented with saturation. On reset all entries are invalid and all counters are `01`.

### Wiring into the pipeline

The prediction has to travel with its instruction so that Execute can check whether the guess was correct. I added a `PredTaken` bit to the IF/ID and ID/EX pipeline registers:

- `PredictTakenF` from the predictor is stored in `if_id_reg` as `PredTakenD`.
- `PredTakenD` is stored in `id_ex_reg` as `PredTakenE`.
- Both registers clear the bit on reset and on a flush, so a flushed instruction never carries a stale prediction.

**Next PC (`pc_top.sv`).** The next PC multiplexer was extended from 3 to 4 inputs:

```sv
case (PCSrcE)
    2'b00: PCNextF = PredictTakenF ? PredictTargetF : PCPlus4F; //follow the predictor
    2'b01: PCNextF = PCTargetE;
    2'b10: PCNextF = ALUResultE & ~32'd1; //jalr
    2'b11: PCNextF = PCPlus4E; //predicted taken but not taken
endcase
```

When Execute has nothing to correct (`00`), Fetch follows the predictor. The new `11` input is needed because a branch that was wrongly predicted taken has to return to the instruction after itself, which is `PCPlus4E`, not the current `PCPlus4F`.

**Correction (`top.sv`).** `PCSrcE` is only non-zero when Execute must override Fetch:

| Condition | `PCSrcE` | Next PC |
|---|---|---|
| `jalr` | `10` | `(rs1 + imm) & ~1` |
| `jal` | `01` | `PCTargetE` |
| Branch taken, predicted not taken | `01` | `PCTargetE` |
| Branch not taken, predicted taken | `11` | `PCPlus4E` |
| Prediction correct, or not a branch | `00` | Predictor |

The hazard unit already flushes Decode and Execute whenever `PCSrcE != 00`, so no changes to it were needed. A correct prediction costs 0 cycles and a misprediction costs 2, the same as an unpredicted taken branch.

**Update connections:** `update_en = BranchE`, `pc_e = PCE`, `taken_e = BranchTakenE`, `target_e = PCTargetE`. When the data cache was integrated, Junhao changed `update_en` to `BranchE & ~StallE` ([`0cb5473`](https://github.com/kushparikhh/risc-v-team9/commit/0cb5473)), so that a branch held in Execute during a cache stall only updates its counter once.

### Testing

`tb/unit/branch_predictor_tb.cpp` ([`31dda78`](https://github.com/kushparikhh/risc-v-team9/commit/31dda78)) tests the module on its own. All 6 tests pass:

| Test | Checks |
|---|---|
| `ResetPredictsNotTakenTest` | After reset, an unseen PC is predicted not taken |
| `LearnsTakenTest` | One taken outcome moves `01` to `10`, and the correct target is predicted |
| `SaturatesTest` | Five taken outcomes saturate at `11`, and one not taken only reaches `10` (still taken) |
| `SwitchesAfterTwoMissesTest` | From `11`, two not taken outcomes are needed to predict not taken |
| `TagMismatchTest` | `0x54` shares an index with `0x14` but has a different tag, so it is not predicted taken |
| `NoUpdateWhenDisabledTest` | Nothing is learned while `update_en` is low |

At CPU level, all of the existing CPU tests passed with the predictor wired in. Tests 6 (all branches, taken and not taken) and 11 (flushing after a taken branch or jump) are the most relevant, since a wrong correction path would change `a0`.

### Results

**First iteration (cold miss):** the branch at `0xBFC00098` is not in the BTB yet, so it is resolved in Execute (`PCSrcE = 01`) and 2 instructions are flushed.

<img width="2400" height="334" alt="Screenshot 2026-12-10 153954" src="https://github.com/user-attachments/assets/d1ae40db-8689-4400-9c3a-047f9cf8fd58" />


**Second iteration (correct prediction):** `PredictTakenF` goes high when the branch is fetched, Fetch jumps straight back to `0xBFC0007C`, and `PCSrcE` stays `00`, so no cycles are lost.

<img width="2374" height="306" alt="Screenshot 2026-12-10 154016" src="https://github.com/user-attachments/assets/b9f7fc8c-ac80-45d3-b847-62770a1feab2" />


I added `TestPdfCycles` to `tb/tests/verify.cpp` ([`404c15d`](https://github.com/kushparikhh/risc-v-team9/commit/404c15d)). It runs the reference `pdf` program with `gaussian.mem`, counts the cycles until `a0` reaches its final value of 15363, and prints the count. For the baseline I tied `update_en` to 0, so the predictor never learns and Fetch always uses `PC + 4`.

| Configuration | `pdf` cycles (gaussian) |
|---|---|
| Pipeline, no predictor (always `PC + 4`) | 199,235 |
| Pipeline, 2-bit predictor + BTB | 167,505 |
| Saving | 31,730 cycles (15.9% fewer, 1.19x speed-up) |

<img width="986" height="194" alt="Screenshot 2026-12-10 151552" src="https://github.com/user-attachments/assets/f76396a0-e0f5-47d7-8435-69e4189b5c34" />

<img width="972" height="196" alt="Screenshot 2026-12-10 151926" src="https://github.com/user-attachments/assets/c6cb41fa-3796-4662-ab3e-480faeaac82f" />

Almost all of the branches in `pdf` are the `BNE` at the bottom of a loop, which is the case where a 2-bit counter performs best.

### Issues encountered

- **Prediction outputs not driven** ([`1d925b3`](https://github.com/kushparikhh/risc-v-team9/commit/1d925b3) to [`31dda78`](https://github.com/kushparikhh/risc-v-team9/commit/31dda78)): my first version of the module contained only the update logic, so `predict_taken` and `predict_target` had no driver. I added the combinational hit check and lookup, and wrote the unit tests at the same time to confirm the counter behaviour.
- **Returning from a wrong "taken" prediction**: the original 3 input multiplexer had no way to go back to the instruction after a branch that was predicted taken but not taken, because `PCPlus4F` by then belongs to the predicted path. I added the `PCPlus4E` input and the `11` case of `PCSrcE` ([`e627ece`](https://github.com/kushparikhh/risc-v-team9/commit/e627ece)).
- **Restoring `update_en` after measuring**: the baseline measurement required `update_en` to be tied to 0. It had to be restored to `BranchE` before committing, otherwise the predictor would have been silently disabled while every test still passed, since the predictor only affects timing and not results.
- **Verilator lint warnings** ([`f603870`](https://github.com/kushparikhh/risc-v-team9/commit/f603870)): with `-Wall` enabled, Verilator reported that bits `[1:0]` of `pc_f` and `pc_e` are never used (instructions are word aligned), and a missing newline at the end of the file. I wrapped the ports in `lint_off UNUSED`, used the `ENTRIES` parameter for the array sizes instead of a hard coded 16, made the reset asynchronous to match the pipeline registers, and added the newline. The branch predictor tests (6/6) and all CPU tests still passed afterwards.


## 7. Caches
### L1 data cache
### L1 instruction cache
### L2 cache

## 8. M Extension

## 9. TinyML + MAC4

## 10. HFT Engine and FPGA (separate branches)

## 11. Testing

## 12. Performance Comparison
| Version | Program | Cycles | Speed-up |
|---|---|---|---|

## 13. AI Use
