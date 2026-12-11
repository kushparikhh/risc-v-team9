# M extension

Branch: [`m-extension`](https://github.com/kushparikhh/risc-v-team9/tree/m-extension) (commits [`077030e`](https://github.com/kushparikhh/risc-v-team9/commit/077030e86) and [`6c05124`](https://github.com/kushparikhh/risc-v-team9/commit/6c05124b1)), merged into `main`.

I added the RV32M extension to our processor, supporting all eight multiplication, division and remainder instructions. I first implemented and tested the extension, then integrated it into the pipelined CPU with the cache.

| Instruction | `funct3` | Result |
|---|---|---|
| `mul` | `000` | Lower 32 bits of the product |
| `mulh` | `001` | Upper 32 bits of signed × signed |
| `mulhsu` | `010` | Upper 32 bits of signed × unsigned |
| `mulhu` | `011` | Upper 32 bits of unsigned × unsigned |
| `div` | `100` | Signed quotient |
| `divu` | `101` | Unsigned quotient |
| `rem` | `110` | Signed remainder |
| `remu` | `111` | Unsigned remainder |

### Multiplication (`alu.sv`)

A 32 bit multiplication can give a 64 bit result, so both operands are sign extended to 64 bits first.


```systemverilog
logic signed [63:0] signed_product;

assign signed_product =
    $signed({{32{ALUop1[31]}}, ALUop1}) *
    $signed({{32{ALUop2[31]}}, ALUop2});
```

```systemverilog
5'b01010: ALUout = signed_product[31:0];  // mul
5'b01011: ALUout = signed_product[63:32]; // mulh

5'b01100: ALUout = signed_product[63:32]
    + (ALUop2[31] ? ALUop1 : 32'b0);      // mulhsu

5'b01101: ALUout = signed_product[63:32]
    + (ALUop1[31] ? ALUop2 : 32'b0)
    + (ALUop2[31] ? ALUop1 : 32'b0);      // mulhu
```

All four use the same product. For `mulhsu` and `mulhu`, a correction is added to the upper half when an operand with its top bit set should have been treated as unsigned.

### Division and remainder (`alu.sv`)

These use the `/` and `%` operators, with `$signed` for `div` and `rem`. The RISC-V specification defines the results of two special cases, which I check for explicitly.

| Case | Quotient | Remainder |
|---|---|---|
| Divide by zero | `0xFFFFFFFF` | The dividend |
| `0x80000000 / -1` (signed overflow) | `0x80000000` | `0` |

### Decoding and the pipeline

The M instructions have the same opcode as other R-type instructions (`0110011`) but `funct7 = 0000001`. When `control_unit.sv` sees this, `funct3` picks the operation.

- `ALUControl` was widened from 4 to 5 bits to fit the new operations, in the control unit, ALU, `id_ex_reg.sv` and `top.sv`.
- The ALU calculates the result in the Execute stage using combinational logic, so the M extension does not need any additional pipeline stages or stalls.
- Forwarding and writeback work the same as for any other R-type instruction.

### Testing

- **`alu_tb`**: a test for each of the eight operations, plus `DivisionByZeroTest` and `SignedDivisionOverflowTest`.
- **`control_unit_tb`**: `MExtensionDecodeTest` checks the control signals for all eight `funct3` values.
- **`13_m_extension.s`**: runs all eight instructions on the full CPU. Each check that passes adds a different power of 2 to `a0`, so 255 means all eight passed.

```asm
# 1) mul: 20 * 6 = 120 (+1)
    addi t0, zero, 20
    addi t1, zero, 6
    mul  t2, t0, t1
    addi t3, zero, 120
    bne  t2, t3, skip1
    addi a0, a0, 1
skip1:
```

```cpp
TEST_F(CpuTestbench, TestMExtension)
{
    setupTest("13_m_extension");
    initSimulation();
    runSimulation(CYCLES);

    EXPECT_EQ(top_->a0, 255);
}
```

All the tests passed, with `a0 = 255`, and the existing CPU tests still passed.

### Limitations

- **Long critical path:** a divider that finishes in one cycle would likely limit the clock frequency in real hardware. A divider that takes several cycles and stalls the pipeline would avoid this.
- **Hardware performance not measured:** I tested the implementation in Verilator but did not measure its area or critical-path delay through synthesis.