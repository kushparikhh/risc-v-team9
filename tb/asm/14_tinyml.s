.text
.globl main
.equ w1, 0x10000            # layer 1 weights
.equ b1, 0x10400            # layer 1 biases
.equ w2, 0x10440            # layer 2 weights
.equ b2, 0x104E0            # layer 2 biases
.equ images, 0x10508        # test images
.equ labels, 0x10788        # image labels
.equ hidden, 0x10800        # hidden layer outputs

# Run the digit classifier on 10 test images
# mac4 multiplies corresponding bytes and adds the products
# After each image a0 = image * 16 + guess
# At the end a0 = number of correct guesses (expected  resulst is 9)

main:
    li      s0, 0               # image number
    li      s1, 0               # correct guesses

next_image:
    li      t0, images
    slli    t1, s0, 6           # image * 64
    add     s2, t0, t1          # start of image
    jal     ra, layer1
    jal     ra, layer2
    slli    t0, s0, 4
    add     a0, t0, a7          # image * 16 + guess
    li      t0, labels
    add     t0, t0, s0
    lbu     t1, 0(t0)           # correct label
    bne     a7, t1, wrong
    addi    s1, s1, 1
wrong:
    addi    s0, s0, 1
    li      t0, 10
    bne     s0, t0, next_image
    mv      a0, s1              # number correct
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

layer2:     # calculate scores for each digit
    li      t0, 0               # digit number
    li      t1, w2              # weights
    li      t2, b2              # biases
    li      a7, 0               # predicted digit
    li      t6, -100000         # highest score

digit_loop:
    lw      a1, 0(t2)
    li      a2, hidden          # hidden values
    mv      a3, t1              # weights
    li      t4, 4               # 16 values, 4 at a time

mac_loop2:
    lw      a4, 0(a2)
    lw      a5, 0(a3)
    .insn r 0x0B, 0, 0, a6, a4, a5    # mac4
    add     a1, a1, a6
    addi    a2, a2, 4
    addi    a3, a3, 4
    addi    t4, t4, -1
    bne     t4, zero, mac_loop2
    bge     t6, a1, not_bigger
    mv      t6, a1              # update highest score
    mv      a7, t0              # update prediction
not_bigger:
    addi    t1, t1, 16
    addi    t2, t2, 4
    addi    t0, t0, 1
    li      t5, 10
    bne     t0, t5, digit_loop
    ret

finish:     # expected result is 9
    bne     a0, zero, finish
