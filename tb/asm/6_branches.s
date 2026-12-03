.text
.globl main 
# Tests the new branches: blt, bge, bltu, bgeu.
# Each check adds a different power of 2 to a0 only if the branch
# went the right way. All correct = 255. A missing bit shows which check failed.
main:
    addi    a0, zero, 0         # scorecard = 0
    addi    t0, zero, -1        # t0 = -1 (signed) = 0xFFFFFFFF (unsigned)
    addi    t1, zero, 1         # t1 = 1
    addi    t2, zero, 5         # t2 = 5

# 1) blt -1 < 1 (signed): should jump -> + 1
    blt     t0, t1, ok1
    jal     zero, skip1
ok1:
    addi    a0, a0, 1
skip1:

# 2) blt 1 < -1 (signed): should NOT jump -> +2
    blt     t1, t0, skip2
    addi    a0, a0, 2
skip2:

# 3) bge 5 >= 5: should jump -> +4
    bge     t2, t2, ok3
    jal     zero, skip3
ok3:
    addi    a0, a0, 4
skip3:

# 4) bge -1 >= 1 (signed): should NOT jump -> +8
    bge     t0, t1, skip4
    addi    a0, a0, 8
skip4:

# 5) bltu 1 < 0xFFFFFFFF (unsigned): should jump -> +16
    bltu    t1, t0, ok5
    jal     zero, skip5
ok5:
    addi    a0, a0, 16
skip5:

# 6) bltu 0xFFFFFFFF < 1 (unsigned): should NOT jump -> +32
    bltu    t0, t1, skip6
    addi    a0, a0, 32
skip6:

# 7) bgeu 0xFFFFFFFF >= 1 (unsigned): should jump -> +64
    bgeu    t0, t1, ok7
    jal     zero, skip7
ok7:
    addi    a0, a0, 64
skip7:

# 8) bgeu 1 >= 5 (unsigned): should NOT jump -> +128
    bgeu    t1, t2, skip8
    addi    a0, a0, 128
skip8:

finish:      # expected result is 255
    beq     zero, zero, finish  # loop forever (always taken)
    