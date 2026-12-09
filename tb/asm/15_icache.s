.text
.globl main

# Tests the instruction cache. When the program moves to a new block of code,
# the cache misses and the processor has to wait for the code
# to be loaded from imem. The results should still be correct.
# far1, far2 and far3 are 0x200 apart, so they all use the same set,
# which only has 2 ways. Each check adds a different power of 2 to a0 if it passes.
# The "+100" instructions should never run. 
#  A final value of 15 means all checks passed.

main:
    addi    a0, zero, 0
    addi    t0, zero, 7         # loop 7 times
    addi    t1, zero, 0

# 1) loop, first time round it misses, after that it should hit
loop:
    addi    t1, t1, 3
    addi    t0, t0, -1
    bne     t0, zero, loop      # t1 = 21
    addi    t2, zero, 21
    bne     t1, t2, skip1
    addi    a0, a0, 1
skip1:

# 2) jump to code that is not cached yet
    addi    t3, zero, 0
    jal     ra, far1            # t3 = 5
    addi    t2, zero, 5
    bne     t3, t2, skip2
    addi    a0, a0, 2
skip2:

# 3) far2 and far3 also go in set 0, so far3 pushes far1 out
    jal     ra, far2            # t4 = 30
    jal     ra, far3            # t5 = t4 + 4 = 34
    addi    t2, zero, 34
    bne     t5, t2, skip3
    addi    a0, a0, 4
skip3:

# 4) far1 was pushed out, so it has to be read from imem again
    jal     ra, far1            # t3 = 10
    addi    t2, zero, 10
    bne     t3, t2, skip4
    addi    a0, a0, 8
skip4:

finish:      # expected result is 15
    bne     a0, zero, finish    # loop forever

.org 0x200
far1:
    addi    t3, t3, 5
    ret
    addi    a0, a0, 100         # should be flushed

.org 0x400
far2:
    addi    t4, zero, 30
    ret

.org 0x600
far3:
    addi    t5, t4, 4
    ret
    