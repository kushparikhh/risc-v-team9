# risc-v-team9


## Pipelining
Changes made and why **(Ensure to clean up properly later)**:
- Write on negative clock edge in reg_file for writeback stage. Therefore the same register can be written to in the first half of a clock cycle and its updated value can be read in the second half.
- 