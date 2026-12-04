.text 
.globl main 
# Hazard test 1: data forwarding
# Each instruction uses a result from 1 or 2 instructions earlier 
# A pipeline without correct forwarding reads stale values -> wrong a0
# Expected a0 = 30 
main:
    addi       t0, zero, 5   # t0 = 5 
    addi       t1, t0, 3     # t0 needed one cycle later
    add        t2, t0, t1    # t0 2 later, t1 1 later
    add        t3, t2, t2    # both inputs 1 later
    addi       t4, zero, 1   # t4 = 1
    sub        t5, t3, t4    # t4 1 later,  t3 2 later
    addi       zero, t5, 100 # writing to x0 is ignored so x0 should stay 0 
    add        t6, zero, t5  # x0 must not be forwarded 
    add        a0, t6, t0    # should be 30

finish:
    bne        a0, zero, finish # loop forever
    