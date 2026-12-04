.text
.globl main
# Tests load-use hazards: an instruction that needs a value straight after it is loaded.
# The pipeline must stall 1 cycle (then forward), or it reads the OLD register value.
# Every load reads 9 from 0x10000, so a correct CPU gives a0 = 18 + 10 + 1 + 9 = 38
main:
    lui     t3, 0x10            # t3 = 0x10000, start of data memory
    addi    t0, zero, 9         # t0 = 9
    sw      t0, 0(t3)           # mem[0x10000] = 9

# 1) lw then add using it straight away (rs1 and rs2 both need it)
    lw      t1, 0(t3)           # t1 = 9
    add     t2, t1, t1          # t2 = 18 (needs t1 next cycle -> stall)

# 2) lw then addi using it straight away
    lw      t4, 0(t3)           # t4 = 9
    addi    t5, t4, 1           # t5 = 10

# 3) lw then sub using it as rs2
    lw      a1, 0(t3)           # a1 = 9
    sub     a2, t5, a1          # a2 = 10 - 9 = 1

# 4) lw then sw storing the loaded value
    lw      a3, 0(t3)           # a3 = 9
    sw      a3, 4(t3)           # mem[0x10004] = 9
    lw      a4, 4(t3)           # a4 = 9 (read it back)

# Add up the results
    add     a0, t2, t5          # a0 = 18 + 10 = 28
    add     a0, a0, a2          # a0 = 29
    add     a0, a0, a4          # a0 = 38

finish:      # expected result is 38
    bne     a0, zero, finish    # loop forever
    