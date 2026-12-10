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
