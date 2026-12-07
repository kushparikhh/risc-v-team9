
.text
.globl main

# Test all eight RV32M instructions.
# Each successful check adds a different power of two to a0.
# Expected final a0 = 255.

main:
    addi a0, zero, 0

# 1) mul: 20 * 6 = 120 (+1)
    addi t0, zero, 20
    addi t1, zero, 6
    mul  t2, t0, t1
    addi t3, zero, 120
    bne  t2, t3, skip1
    addi a0, a0, 1
skip1:

# 2) mulh: upper half of (-2147483648 * 2) = -1 (+2)
    lui  t0, 0x80000
    addi t1, zero, 2
    mulh t2, t0, t1
    addi t3, zero, -1
    bne  t2, t3, skip2
    addi a0, a0, 2
skip2:

# 3) mulhsu: upper half of (-2 * 0xFFFFFFFF) = -2 (+4)
    addi t0, zero, -2
    addi t1, zero, -1
    mulhsu t2, t0, t1
    addi t3, zero, -2
    bne  t2, t3, skip3
    addi a0, a0, 4
skip3:

# 4) mulhu: upper half of (0xFFFFFFFF * 0xFFFFFFFF) = 0xFFFFFFFE (+8)
    mulhu t2, t1, t1
    addi t3, zero, -2
    bne  t2, t3, skip4
    addi a0, a0, 8
skip4:

# 5) div: -20 / 6 = -3 (+16)
    addi t0, zero, -20
    addi t1, zero, 6
    div  t2, t0, t1
    addi t3, zero, -3
    bne  t2, t3, skip5
    addi a0, a0, 16
skip5:

# 6) divu: 0xFFFFFFFF / 2 = 0x7FFFFFFF (+32)
    addi t0, zero, -1
    addi t1, zero, 2
    divu t2, t0, t1
    li   t3, 0x7FFFFFFF
    bne  t2, t3, skip6
    addi a0, a0, 32
skip6:

# 7) rem: -20 % 6 = -2 (+64)
    addi t0, zero, -20
    addi t1, zero, 6
    rem  t2, t0, t1
    addi t3, zero, -2
    bne  t2, t3, skip7
    addi a0, a0, 64
skip7:

# 8) remu: 0xFFFFFFFF % 2 = 1 (+128)
    addi t0, zero, -1
    addi t1, zero, 2
    remu t2, t0, t1
    addi t3, zero, 1
    bne  t2, t3, skip8
    addi a0, a0, 128
skip8:

finish:
    beq zero, zero, finish
