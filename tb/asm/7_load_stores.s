.text
.globl main 
# Tests the new load and stores: sh, lh, lhu (plus lbu/lw to check)
# Each check adds a power of 2 to a0 only if correct, thus a fully correct procedure should yield 63
main:
    addi    a0, zero, 0         # scorecard = 0
    lui     t3, 0x10            # t3 = 0x10000, start of data memory
    sw      zero, 0(t3)         # clear bytes 0-3
    sw      zero, 4(t3)         # clear bytes 4-7
    addi    t0, zero, -1        # t0 = -1 = 0xFFFFFFFF
    lui     t2, 0x10
    addi    t2, t2, -1          # t2 = 0x0000FFFF (expected half, unsigned)
    addi    t4, zero, 255       # t4 = 255 (expected byte, unsigned)

    sh      t0, 0(t3)           # write FF FF into bytes 0 and 1 only

# 1) lw: sh only wrote 2 bytes -> 0x0000FFFF -> +1
    lw      t1, 0(t3)
    bne     t1, t2, skip1
    addi    a0, a0, 1
skip1:
# 2) lh: signed half -> -1 -> +2
    lh      t1, 0(t3)
    bne     t1, t0, skip2
    addi    a0, a0, 2
skip2:
# 3) lhu: unsigned half -> 65535 -> +4
    lhu     t1, 0(t3)
    bne     t1, t2, skip3
    addi    a0, a0, 4
skip3:
# 4) lb: signed byte -> -1 -> +8
    lb      t1, 1(t3)
    bne     t1, t0, skip4
    addi    a0, a0, 8
skip4:
# 5) lbu: unsigned byte -> 255 -> +16
    lbu     t1, 1(t3)
    bne     t1, t4, skip5
    addi    a0, a0, 16
skip5:
# 6) lh at +2: neighbours untouched -> 0 -> +32
    lh      t1, 2(t3)
    bne     t1, zero, skip6
    addi    a0, a0, 32
skip6:

finish:      # expected result is 63
    bne     a0, zero, finish    # loop forever
    