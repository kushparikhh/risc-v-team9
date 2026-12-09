.text
.globl main

# Tests the pipeline data cache. A load miss should stall the pipeline
# until the cache block arrives, then execution should continue normally.
# Each successful check adds a power of 2 to a0. The "+100" instructions
# should never execute. A final value of 15 means all checks passed.

main:
    addi    a0, zero, 0
    lui     t3, 0x10            # t3 = 0x10000
    addi    t0, zero, 9
    sw      t0, 0(t3)           # put 9 in memory

# 1) first load misses
    lw      t1, 0(t3)           # should be 9
    bne     t1, t0, skip1
    addi    a0, a0, 1
skip1:

# 2) same address again should hit now
    lw      t1, 0(t3)
    bne     t1, t0, skip2
    addi    a0, a0, 2
skip2:

# 3) forwarding while the cache is stalling
    addi    t2, zero, 5
    lw      t1, 16(t3)          # different block so it misses
    add     t4, t2, zero        # t2 has to come from writeback here
    addi    t5, zero, 5
    bne     t4, t5, skip3
    addi    a0, a0, 4
skip3:

# 4) branch while the cache is stalling
    lw      t1, 32(t3)          # miss again
    beq     zero, zero, ok4
    addi    a0, a0, 100         # should be flushed
    addi    a0, a0, 100         # should be flushed
ok4:
    addi    a0, a0, 8

finish:      # expected result is 15
    bne     a0, zero, finish    # loop forever
