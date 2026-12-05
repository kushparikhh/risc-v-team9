# risc-v-team9


## Pipelining
Changes made and why **(Ensure to clean up properly later)**:
- Write on negative clock edge in reg_file for writeback stage. Therefore the same register can be written to in the first half of a clock cycle and its updated value can be read in the second half.
- Moved branching commands to be handled during the execute stage. Replaced with assigning Jalr to its appropriate opcode.
- Moved branching logic to execute stage so pc.top module only handles fetching

## Bugs found. Comment on them later 
- **Load-use stall did not flush Execute**, so the dependent instruction executed twice. This was invisible when the second execution overwrote the first, and was only caught by a test where the instruction reads its own destination (`lw t2; addi t2, t2, 1`).
- **Forwarding `ALUResultM` alone would give wrong values after `lui`/`jal`.** Fixed with `ForwardDataM`.
- **Lint (`verilator -Wall`) caught wiring errors** (an undriven forwarding select, an `assign` accidentally commented out). Lint is run before every commit.