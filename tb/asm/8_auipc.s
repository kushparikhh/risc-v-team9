.text
.globl main
# Tests auipc: rd = PC + (imm << 12).
# Two auipc's 4 bytes apart, one with imm 1, so the difference is 4 + 0x1000 = 4100.
main:
    auipc   t0, 0               # t0 = PC of this instruction
    auipc   t1, 1               # t1 = (PC + 4) + 0x1000
    sub     a0, t1, t0          # a0 = 0x1004 = 4100

finish:      # expected result is 4100
    bne     a0, zero, finish    # loop forever
    