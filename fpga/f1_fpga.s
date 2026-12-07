# F1 starting lights for the Basys 3 (CPU at 25 MHz, delay loop = 4 cycles per iteration)
# Lights fill one by one, hold for a RANDOM time, then go out.
# fpga_top.sv times how long you take to press the button after lights out.
.text
.global main
main:
    li   s0, 1                  # LFSR state (7-bit, must never be 0)

round:
    li   a0, 0                  # all lights off
    li   t1, 255                # target: all 8 lights on

lights_on:
    slli a0, a0, 1              # shift lights left
    addi a0, a0, 1              # turn on the next light

    # Step the 7-bit LFSR (x^7 + x^6 + 1) once per light: new bit = bit6 XOR bit5
    srli t2, s0, 6
    srli t3, s0, 5
    xor  t2, t2, t3
    andi t2, t2, 1
    slli s0, s0, 1
    or   s0, s0, t2
    andi s0, s0, 0x7F           # keep 7 bits (1..127)

    li   t0, 3125000            # 0.5 s per light
    jal  ra, delay
    bne  a0, t1, lights_on      # until all 8 are on

    # Random hold: 0.5 s + LFSR * 131072 iterations (adds up to ~2.7 s)
    slli t0, s0, 17
    li   t3, 3125000
    add  t0, t0, t3
    jal  ra, delay

    li   a0, 0                  # LIGHTS OUT: the reaction timer starts here
    li   t0, 25000000           # 4 s with lights off: time to react and read the result
    jal  ra, delay
    j    round

delay:                          # waits t0 iterations (t0 must be > 0)
    addi t0, t0, -1
    bne  t0, zero, delay
    ret
