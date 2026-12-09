# Software trader: mean reversion with a position limit
# Reads prices from hft_io (base 0xFFFF0000) and sends orders to it.
# Strategy: if price fell, buy (+1), if price rose, sell (-1)
# Risk check: never let position go outside [-5, +5]

main:
    lui  s1, 0xFFFF0          # s1 = 0xFFFF0000, base address of hft_io
    li   s4, 5                # s4 = max position
    li   s5, -5               # s5 = min position
    li   s3, 0                # s3 = our copy of the position
    lw   s2, 0(s1)            # s2 = last TICK_SEQ seen
    lw   s6, 4(s1)            # s6 = last price seen

wait_tick:
    lw   t0, 0(s1)            # poll TICK_SEQ
    beq  t0, s2, wait_tick    # unchanged -> no new price yet, keep polling
    mv   s2, t0               # remember this tick

    lw   t1, 4(s1)            # t1 = new price
    li   t2, 1                # assume buy
    blt  t1, s6, have_side    # price fell -> buy
    li   t2, -1               # otherwise sell
have_side:
    mv   s6, t1               # new price becomes the reference

    add  t3, s3, t2           # t3 = position after this order
    blt  s4, t3, wait_tick    # would exceed +5 -> skip order
    blt  t3, s5, wait_tick    # would go below -5 -> skip order

    sw   t2, 8(s1)            # send order (write to ORDER)
    mv   s3, t3               # update our position
    mv   a0, s3               # expose position on a0 (debug/display)
    j    wait_tick
