.text
.globl main 
# Tests control hazards: after a TAKEN branch/jump the pipeline has already
# fetched the next 2 instructions, so they must be flushed (turned into NOPs).
# Each "+100" must never run. A not-taken branch must NOT flush anything.
# Correct CPU gives a0 = 1 + 2 + 4 + 8 + 16 = 31
main:
    addi a0, zero, 0    #a0 = 0 

    # 1 - taken branch
    beq  zero, zero, skip1 
    addi a0, a0, 100
    addi a0, a0, 100 
skip1:
    addi a0, a0, 1

    # 2 - jal
    jal     ra, skip2           # always jumps
    addi    a0, a0, 100         # must be flushed
    addi    a0, a0, 100         # must be flushed
skip2:
    addi    a0, a0, 2           # a0 = 3

    # 3 - jalr 
    la      t0, skip3           # t0 = address of skip3
    jalr    zero, 0(t0)         # jump to skip3
    addi    a0, a0, 100         # must be flushed
    addi    a0, a0, 100         # must be flushed
skip3:
    addi    a0, a0, 4           # a0 = 7

    # 4 - not taken branch: nothing flushed
    bne     zero, zero, finish  # never taken
    addi    a0, a0, 8           # must run: a0 = 15
    addi    a0, a0, 16          # must run: a0 = 31

finish:      # expected result is 31
    bne     a0, zero, finish    # loop forever
