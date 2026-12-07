.text
.globl main
.equ w1, 0x10000            # layer 1 weights
.equ b1, 0x10400            # layer 1 biases
.equ images, 0x10508        # test images
.equ hidden, 0x10800        # hidden layer outputs

# Run the first layer on one test image
# mac4 multiplies corresponding bytes and adds the products

main:
    li      s0, images
    mv      s2, s0              # start of image
    jal     ra, layer1

finish:
    j       finish

layer1:     # hidden values = relu(pixels . weights + bias) >> 6
    li      t0, 0               # neuron number
    li      t1, w1              # weights
    li      t2, b1              # biases
    li      t3, hidden          # hidden values

neuron_loop:
    lw      a1, 0(t2)           # start with bias
    mv      a2, s2              # pixels
    mv      a3, t1              # weights
    li      t4, 16              # 64 pixels, 4 at a time

mac_loop1:
    lw      a4, 0(a2)
    lw      a5, 0(a3)
    .insn r 0x0B, 0, 0, a6, a4, a5    # mac4
    add     a1, a1, a6
    addi    a2, a2, 4
    addi    a3, a3, 4
    addi    t4, t4, -1
    bne     t4, zero, mac_loop1
    bge     a1, zero, positive
    li      a1, 0               # relu
positive:
    srai    a1, a1, 6
    sb      a1, 0(t3)
    addi    t1, t1, 64
    addi    t2, t2, 4
    addi    t3, t3, 1
    addi    t0, t0, 1
    li      t5, 16
    bne     t0, t5, neuron_loop
    ret
