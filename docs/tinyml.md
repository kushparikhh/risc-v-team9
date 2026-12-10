# **Quick Access**


[TinyML and the MAC4 instruction](#tinyml-and-the-mac4-instruction)

[Running the network in assembly](#running-the-network-in-assembly)

[Vbuddy demo](#vbuddy-demo)

[Testing and performance](#testing-and-performance)

[Performance results](#performance)

[Downsides and limitations](#downsides-and-limitations)



# TinyML and the MAC4 instruction

We added our own instruction, `mac4`, and used it to run a small neural network on our CPU that recognises handwritten digits. The network gets 9 of the 10 test images right, which is exactly the same as the Python model, and `mac4` makes it 24.0x faster than the same program using only RV32I instructions.

`mac4 rd, rs1, rs2` treats each register as 4 signed bytes. It multiplies each byte of `rs1` with the same byte of `rs2` and adds the 4 products together, so one instruction does 4 multiply adds.

```
rd = rs1[7:0]*rs2[7:0] + rs1[15:8]*rs2[15:8] + rs1[23:16]*rs2[23:16] + rs1[31:24]*rs2[31:24]
```

The network takes the 64 pixels of an 8x8 image, works out 16 hidden values, and then gives 10 scores, one for each digit. We trained it in Python, turned the weights into 8 bit integers (**INT8**), and put the weights, 10 test images and their answers into `tb/reference/tinyml.mem`. The program `14_tinyml.s` then runs both layers using `mac4`, picks the digit with the highest score for each image, and counts how many of the 10 it got right.

Without `mac4`, a plain RV32I CPU has to multiply with shift and add in software, which needs a loop for every single multiply. Almost all of the work in the network is multiply adds, and since 8 bit weights and pixels each fit in one byte, 4 of them fit in one register, so it made sense to do 4 at once.

This was done on the branch [`tinyml`](https://github.com/kushparikhh/risc-v-team9/tree/tinyml), which was merged into `main`.

| Part | Who |
|---|---|
| Training, INT8 quantisation, exporting the weights and images (`train.py`, `export.py`) | Kush |
| `mac4` in the ALU and control unit, ALU tests | Junhao |
| Inference program in assembly (`14_tinyml.s`) | Junhao |
| Vbuddy demo (`top-tinyml_tb.cpp`) | Junhao |
| Software version and cycle benchmark (`16_tinyml_soft.s`), merging into `main` | Kush |

## Demo video

This video shows the TinyML demo running on our CPU with the Vbuddy.

https://github.com/user-attachments/assets/c11d9ac8-324e-48a0-b7f7-6d5ff080835a

## Demonstrating the problem

To show the cost, we wrote a version of the same program where `mac4` is replaced by a software function, `soft_mac4`, in `16_tinyml_soft.s`. Everything else, including the data and the answer, is the same.

**1. How many multiply adds one image needs**

- Layer 1 has 16 neurons, and each one looks at all 64 pixels, so that is 64 x 16 = 1,024 multiply adds.
- Layer 2 has 10 scores, and each one looks at all 16 hidden values, so that is 16 x 10 = 160 multiply adds.
- So one image needs 1,184 multiply adds, and the 10 test images need 11,840.

**2. Doing them in software**

```
soft_mac4:  # a6 = a4 . a5 using only RV32I, 4 signed bytes each
    li      a6, 0
    li      s3, 4               # 4 byte pairs
byte_loop:
    slli    s4, a4, 24
    srai    s4, s4, 24          # signed byte from a4
    slli    s5, a5, 24
    srai    s5, s5, 24          # signed byte from a5
    li      s6, 0               # product
    bge     s5, zero, mul_loop
    sub     s5, zero, s5        # make multiplier positive
    sub     s4, zero, s4
mul_loop:
    beq     s5, zero, mul_done
    andi    s7, s5, 1
    beq     s7, zero, skip_add
    add     s6, s6, s4
skip_add:
    slli    s4, s4, 1
    srli    s5, s5, 1
    j       mul_loop
mul_done:
    add     a6, a6, s6
    srli    a4, a4, 8           # next byte
    srli    a5, a5, 8
    addi    s3, s3, -1
    bne     s3, zero, byte_loop
    jalr    zero, 0(s11)
```

- Every byte has to be taken out of the register and sign extended by shifting it left by 24 with `slli` and back with `srai`.
- If the multiplier is negative, both numbers are flipped so the loop only has to deal with a positive multiplier.
- `mul_loop` then goes through the multiplier one bit at a time, adding `s4` when the bit is 1, which can take up to 8 rounds for one byte.
- This is all just to do what `mac4` does in one instruction.

**3. What this costs**

- The software version took **767,685 cycles** for the 10 images, which is about 76,800 cycles per image.
- That is about 260 cycles for each group of 4 multiply adds (767,685 / 2,960 groups), once the loop around it is counted.

**4. What should happen**

One instruction should take the 4 pixels and 4 weights that are already in two registers and give back the sum of the 4 products in one cycle, like `add` does.

## Training the network (train.py)

We used `train.py` to train the network and turn it into integers. It uses the 8x8 digits from `sklearn`, which has 1,797 images where every pixel is a whole number from 0 to 16. We split them 80/20 into training and test images with `random_state=0`, so the split is the same every time, which leaves 360 test images. The network is an `MLPClassifier` with 64 inputs, one hidden layer of 16 ReLU neurons and 10 outputs.

Our CPU has no floating point, so the network has to be turned into integers.

```python
s1 = 127 / np.max(np.abs(W1))
W1q = np.round(W1 * s1).astype(np.int32)
b1q = np.round(b1 * s1).astype(np.int32)

h_train = np.maximum(X_train.astype(np.int32) @ W1q + b1q, 0)
shift = max(0, int(np.ceil(np.log2(h_train.max() / 127))))

s2 = 127 / np.max(np.abs(W2))
W2q = np.round(W2 * s2).astype(np.int32)
b2q = np.round(b2 * s1 / 2**shift * s2).astype(np.int32)
```

-   **STEP 1.** We multiply all layer 1 weights by `s1`, so the biggest weight becomes 127, and round them. Now every weight fits in a signed byte. The bias `b1` uses the same `s1` so it still matches the sum it gets added to, but it is kept as a 32 bit integer.
-   **STEP 2.** We run layer 1 on the training images using only integers and find the biggest hidden value, which was 7966. `shift` is how many times we have to halve that to get it to 127 or less. This gave `shift = 6`, and 7966 >> 6 = 124, so every hidden value fits in a byte as well. This matters because a hidden value over 127 would wrap round to a negative number when it is stored as a signed byte, and layer 2 would get the wrong input.
-   **STEP 3.** Layer 2 is turned into integers the same way with `s2`. The bias `b2` has to be scaled by `s1`, the shift and `s2`, because the hidden values it gets added to have already been scaled by all three.
-   The guess is just the digit with the biggest of the 10 scores, so we don't need softmax or anything else at the end.
-   We also wrote `predict_int()`, which does exactly what the CPU does. It only uses integers, applies ReLU and `>> shift`, and then picks the biggest score. This meant we could check the INT8 network in Python before writing any assembly.

<img width="270" height="148" alt="tinyml_python_accuracy" src="https://github.com/user-attachments/assets/c55a3b85-aac4-45c6-82c8-331dd45e7083" />


- The normal network got 95.83% of the 360 test images right, and the INT8 version also got 95.83% (345 / 360). So turning the weights into integers didn't lose any accuracy.
- `train.py` also saves the first 5 test images with their guesses, shown below.

<img width="640" height="480" alt="test_guesses" src="https://github.com/user-attachments/assets/bfe2f265-025c-4584-a583-a8175e9a0cea" />


- Python gets 9 of the first 10 test images right. Image 3 is a 6, but it guesses 4.

## Exporting the data (export.py)

We used `export.py` to write everything the CPU needs into one file, `tinyml.mem`, which is loaded into data memory at `0x10000` like the other `.mem` files.

```python
for w in W1q.T.flatten():
    data.append(int(w) & 0xFF)

for b in b1q:
    b = int(b) & 0xFFFFFFFF
    data += [b & 0xFF, (b >> 8) & 0xFF, (b >> 16) & 0xFF, b >> 24]
```

| Address | What | Size |
|---|---|---|
| `0x10000` | Layer 1 weights (16 neurons x 64) | 1024 bytes |
| `0x10400` | Layer 1 biases | 16 x 4 bytes |
| `0x10440` | Layer 2 weights (10 digits x 16) | 160 bytes |
| `0x104E0` | Layer 2 biases | 10 x 4 bytes |
| `0x10508` | 10 test images (8x8, pixels 0 to 16) | 640 bytes |
| `0x10788` | 10 answers | 10 bytes |
| `0x10800` | Hidden values (written by the program) | 16 bytes |

-   We used `W1q.T` (the weights flipped round) so the weights are stored one neuron at a time, with the 64 weights for a neuron next to each other. This means one `lw` gets 4 weights that line up with the 4 pixels from one `lw` of the image.
-   `& 0xFF` turns a negative weight into its two's complement byte, for example -19 becomes `0xED`. `mac4` then reads it back as -19 because it treats the bytes as signed.
-   The biases are 32 bits, because they are added to the 32 bit sum and never go through `mac4`. They are split into 4 bytes with the lowest byte first (little endian), so `lw` reads them back as the right number.
-   The pixels are 0 to 16, so they are still positive when `mac4` reads them as signed bytes.
-   The whole file is 1,938 bytes.

## Encoding mac4

`mac4` uses the R-type format with the opcode `0001011`. This is the custom 0 opcode, which RISC-V leaves free for extra instructions, so it can't clash with a real instruction. The assembler has no name for `mac4`, so in the program we wrote it with the `.insn` directive.

```
.insn r 0x0B, 0, 0, a6, a4, a5    # mac4
```

| Bits | 31 to 25 | 24 to 20 | 19 to 15 | 14 to 12 | 11 to 7 | 6 to 0 |
|---|---|---|---|---|---|---|
| Field | `funct7` | `rs2` | `rs1` | `funct3` | `rd` | `op` |
| `mac4 a6, a4, a5` | `0000000` | `01111` (`a5`) | `01110` (`a4`) | `000` | `10000` (`a6`) | `0001011` |

- Put together this is `0x00F7080B`, which is what shows up in the disassembly.
- We add the `mac4` result to the running sum with a normal `add` afterwards, instead of making `mac4` add to `rd` itself. This keeps `mac4` a normal instruction with two sources and one destination, so it fits the register file and the pipeline without any new paths.

## Changes to alu.sv

The only change to `alu.sv` was the `mac4` logic and one new case.

```systemverilog
     // needed for tinyml
     // multiply each byte of ALUop1 with the same byte of ALUop2 and add them up
     logic signed [15:0] P0, P1, P2, P3;
     logic        [31:0] Dot4;

     assign P0 = $signed(ALUop1[7:0])   * $signed(ALUop2[7:0]);
     assign P1 = $signed(ALUop1[15:8])  * $signed(ALUop2[15:8]);
     assign P2 = $signed(ALUop1[23:16]) * $signed(ALUop2[23:16]);
     assign P3 = $signed(ALUop1[31:24]) * $signed(ALUop2[31:24]);
     assign Dot4 = {{16{P0[15]}}, P0} + {{16{P1[15]}}, P1} + {{16{P2[15]}}, P2} + {{16{P3[15]}}, P3};
```

```systemverilog
        5'b10010: ALUout = Dot4; //mac4
```

-   **STEP 1.** We split each 32 bit input into 4 bytes. Byte 0 of `ALUop1` is multiplied with byte 0 of `ALUop2`, byte 1 with byte 1, and so on.
-   **STEP 2.** Each byte is cast with `$signed`, so a byte like `0xFF` is -1 and not 255. The product of two signed 8 bit numbers always fits in 16 bits, so `P0` to `P3` are 16 bits.
-   **STEP 3.** Each product is sign extended to 32 bits (`{16{P0[15]}}`) before adding, so a negative product stays negative in the sum.
-   **STEP 4.** `Dot4` is worked out all the time, the same as the other ALU results, but it only goes to `ALUout` when `ALUctrl` is the `mac4` code.
-   This is all combinational, so `mac4` finishes in the Execute stage in one cycle, like any other ALU instruction.

For example, with `ALUop1 = 0x100B0000` (pixels 0, 0, 11, 16) and `ALUop2 = 0x1DED3300` (weights 0, 51, -19, 29), `Dot4 = 0 + 0 + (11 x -19) + (16 x 29) = -209 + 464 = 255`.

**Important.** In our first version the `Dot4` logic was there but there was no `case` for it, so `mac4` would have fallen into `default` and given 0. We fixed this by adding the missing line soon after.

## Changes to control_unit.sv

We gave `mac4` its own opcode in the main decoder and used the spare `ALUOp` value `11`.

```systemverilog
        //mac4, our own instruction for the TinyML layers
        7'b0001011: begin
            RegWrite  = 1'b1;
            ALUOp     = 2'b11;
        end
```

```systemverilog
        2'b11:   ALUControl = 5'b10010;          // mac4
```

-   `mac4` writes its answer to `rd`, so `RegWrite = 1`.
-   It uses the normal R-type fields, so everything else is left at the default. `ALUSrcA = 0` uses `rs1` instead of the PC, `ALUSrcB = 0` uses `rs2` instead of an immediate, `MemWrite = 0`, and `ResultSrc = 00` writes the ALU result.
-   `ALUOp` only used `00`, `01` and `10` before, so `11` was free. This means `mac4` doesn't need to look at `funct3` or `funct7` at all, and the ALU decoder only needed one new line.

## Why the hazard unit didn't need changing

-   `mac4` reads `rs1` and `rs2` from the same bits as every R-type instruction, so the hazard unit sees its source registers the normal way.
-   In the program, `mac4` comes straight after `lw a5`, so it needs `a5` before the load has finished. The hazard unit already stalls for this, the same as it would for an `add` after a load.
-   The next instruction, `add a1, a1, a6`, needs the `mac4` result straight away. `mac4` uses `ResultSrc = 00`, so `ForwardDataM` picks `ALUResultM` and the result is forwarded like any other ALU instruction.
-   So the pipeline, forwarding and the caches all worked with `mac4` without any changes.

## Problems when merging with the M extension

**1. The ALU code clash**

At first `mac4` used the 4 bit code `1010`. The M extension was being added at the same time, and it made `ALUControl` 5 bits with `mul` on `01010`. If the two branches had just been merged, `mac4` would have run as a `mul`. So when merging, we moved `mac4` to the unused code `10010` in `alu.sv`, `control_unit.sv` and `alu_tb.cpp`, and ran all the tests again.

**2. The test number clash**

Both branches had added a test program numbered 13 (`13_m_extension.s` and `13_tinyml.s`). We renamed ours to `14_tinyml.s` and changed `verify.cpp` to match.


# Running the network in assembly

We wrote `tb/asm/14_tinyml.s` to run both layers on all 10 test images. At first it only ran layer 1 on one image. Then we added layer 2, the loop over the 10 images and the accuracy count.

| Register | Used for |
|---|---|
| `s0` | Image number (0 to 9) |
| `s1` | Number of correct guesses |
| `s2` | Address of the current image |
| `a1` | Running sum for the neuron or digit |
| `a2`, `a3` | Addresses of the next 4 inputs and the next 4 weights |
| `a4`, `a5` | 4 inputs and 4 weights loaded from memory |
| `a6` | Result of `mac4` |
| `a7` | Best digit so far (the guess) |
| `t6` | Best score so far |

## main

This is used to go through the 10 images and count how many were right.

```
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
```

-   **STEP 1.** Each image is 64 bytes, so the start of image `s0` is `images + s0 * 64`, which we work out with `slli 6`.
-   **STEP 2.** We call `layer1` then `layer2`. After `layer2`, the guess is in `a7`.
-   **STEP 3.** We set `a0 = image * 16 + guess`. The guess is always less than 16, so the image number and the guess can both be read back from `a0`. This also makes every guess easy to see in the waveform, and the Vbuddy demo uses it.
-   **STEP 4.** We load the correct answer with `lbu` and add 1 to `s1` if the guess matches.
-   At the end, `a0` is set to `s1`, so the testbench only has to check one number.

## layer1

This function is used to work out the 16 hidden values for one image.

```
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
```

-   **STEP 1.** Each neuron starts with its bias in `a1`.
-   **STEP 2.** `mac_loop1` loads 4 pixels and 4 weights with two `lw`s, and `mac4` adds their 4 products to `a1`. 16 rounds cover all 64 pixels, instead of 64 rounds without `mac4`.
-   **STEP 3.** If the sum is negative we set it to 0 (ReLU) with `bge` and `li`. Then `srai 6` shrinks it the same way as `train.py`, so it fits in one byte, and `sb` stores it in the hidden area.
-   **STEP 4.** We move on to the next neuron's 64 weights (`t1 + 64`), its bias (`t2 + 4`) and the next hidden byte (`t3 + 1`).
-   Because the hidden values are stored as bytes next to each other, layer 2 can load them 4 at a time with `lw`, the same as the pixels.

## layer2

This function is used to work out the score for each digit and keep the biggest one.

```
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
```

-   `mac_loop2` is the same as `mac_loop1`, but with the 16 hidden values as the input, so it only takes 4 rounds per digit.
-   We start the highest score `t6` at -100,000, so the first digit's score is always bigger and replaces it.
-   `bge t6, a1` skips the update if the new score isn't bigger. This means if two digits have the same score, the lower digit is kept.
-   There is no ReLU or shift on layer 2, because we only need to know which score is the biggest.
-   With both layers, one image needs 296 `mac4` instructions (16 x 16 + 4 x 10) instead of 1,184 separate multiplies.

## How the pipeline runs mac_loop1

We looked at one round of `mac_loop1` in gtkWave, when both loads hit in the data cache.

<img width="845" height="147" alt="tinyml_loop_stall" src="https://github.com/user-attachments/assets/0f2af0ff-5148-4699-a417-a7e356624f6c" />


- The loop has 8 instructions, but one round takes 9 cycles.
- When `mac4` reaches Decode, `lw a5` is still in Execute, so `StallF` goes high, `mac4` waits in Decode for one cycle and `FlushE` puts a bubble into Execute (`PCE = 0`). This is the load use stall.
- `bne` at the bottom of the loop is predicted taken by the branch predictor, so Fetch jumps straight back to `0xBFC0007C` and no cycles are lost there.
- When one of the loads misses in the data cache, `CacheStall` holds the whole pipeline while the line is fetched, so that round takes longer.

**Downside.** The load use stall costs one cycle in every round, which is 296 cycles per image. If the two `addi` instructions are moved between the loads and `mac4`, the stall goes away because `a5` is ready by the time `mac4` needs it. We tested this on the final `main` and it took 29,876 cycles instead of 32,836 (9% fewer), with the same answers. The repo still has the original order.


# Vbuddy demo

We wrote `tb/vbuddy/top-tinyml_tb.cpp` to show each test image and the CPU's guess. We first wrote it without the board, then ran it on the real Vbuddy and it worked. The video at the [top of this page](#demo-video) shows it running.

## top-tinyml_tb.cpp

The testbench reads `data.hex` (the same `tinyml.mem` the CPU uses) into its own array `mem`, only so it can draw the images and check the answers.

```cpp
// print the image(8 by 8 wide) in the terminal, the images start at byte 1288
void drawImage(int image) {
    for (int row = 0; row < 8; row++) {
        for (int col = 0; col < 8; col++) {
            int pixel = mem[1288 + image * 64 + row * 8 + col];   // 0 to 16
            if (pixel > 8)      printf("##");
            else if (pixel > 0) printf("..");
            else                printf("  ");
        }
        printf("\n");
    }
}
```

-   The images start at byte 1288, which is `0x508`, the same place as `images` in the assembly.
-   Each pixel is printed as 2 characters so the image looks square in the terminal. Dark pixels (above 8) are `##`, light ones are `..`, and 0 is printed as two spaces.

```cpp
    // 5. Run the program, every time a0 changes show the new guess
    int last = 0;
    int shown = 0;
    for (int cycle = 0; cycle < MAX_CYCLES; cycle++) {
        tick();
        if ((int)top->a0 != last) {
            last = top->a0;
            if (shown < 10) {
                int image = last >> 4;     // a0 = image * 16 + guess
                int guess = last & 0xF;
                int answer = mem[1928 + image];   // the answers start at byte 1928

                printf("\nimage %d\n", image);
                drawImage(image);
                printf("guess %d, answer %d\n", guess, answer);

                vbdHex(4, image);
                vbdHex(1, guess);
                if (guess == answer) vbdHeader("right");
                else                 vbdHeader("wrong");

                shown++;
                while (!vbdFlag()) {}   // wait for the button
            }
            else {
                printf("\n%d out of 10 right\n", last);
                vbdHeader("done");
            }
        }
        if (Verilated::gotFinish() || vbdGetkey() == 'q') break;
    }
```

-   **STEP 1.** We run the CPU one clock cycle at a time and watch `a0`. `a0` only changes once per image, so every change means a new guess.
-   **STEP 2.** We split `a0` back into the image number (`a0 >> 4`) and the guess (`a0 & 0xF`), and read the right answer from byte 1928 (`0x788`).
-   **STEP 3.** The image and the guess are printed in the terminal. On the Vbuddy, hex display 4 shows the image number, hex display 1 shows the guess, and the header says "right" or "wrong".
-   **STEP 4.** We set `vbdSetMode(1)` so the rotary button works as a one shot flag, and wait for it before running the CPU any further. This means you can look at each image for as long as you want.
-   After the 10th image, `a0` changes to the number correct, so the last message is "9 out of 10 right".


# Testing and performance

## Testing mac4 in the ALU

We added two tests to `alu_tb.cpp`.

```cpp
TEST_F(AluTestbench, Mac4Test)
{
    top->ALUop1 = 0x01010101;
    top->ALUop2 = 0x02020202;
    top->ALUctrl = 0b10010;       // mac4
    top->eval();
    EXPECT_EQ(top->ALUout, 8);   // 1*2 four times
}

//Negative test is needed to test for signed numbers in alu
TEST_F(AluTestbench, Mac4NegativeTest)
{
    top->ALUop1 = 0x000000FF;
    top->ALUop2 = 0x00000005;
    top->ALUctrl = 0b10010;                // mac4
    top->eval();
    EXPECT_EQ(top->ALUout, 0xFFFFFFFB);   // -5
}
```

<img width="301" height="107" alt="tinyml_alu_tests" src="https://github.com/user-attachments/assets/67ce601f-f0e8-4968-a0a0-fc3d3b8857e3" />


- `Mac4Test` checks that all 4 byte pairs are used, as 1 x 2 four times gives 8.
- `Mac4NegativeTest` checks that `0xFF` is read as -1, so the answer is -5 (`0xFFFFFFFB`).
- All 28 ALU tests passed with the 5 bit `ALUControl` on `main`.

## Checking that the tests catch mistakes

To check the tests would catch a real mistake, we removed the 8 `$signed` casts, so `mac4` treated every byte as unsigned, and ran the tests again.

<img width="344" height="202" alt="tinyml_unsigned_check" src="https://github.com/user-attachments/assets/51324895-f16d-4110-b18a-1f1e95542e07" />


| Test | Expected | With unsigned bytes |
|---|---|---|
| `Mac4Test` | 8 | 8 (still passes) |
| `Mac4NegativeTest` | -5 | 1275 |
| `TestTinyML` (correct guesses) | 9 | 4 |

- `Mac4Test` still passed, because all of its bytes are positive. This is why we needed the negative test as well.
- `Mac4NegativeTest` gave 1275, which is 255 x 5, so it caught the mistake straight away.
- The full program only got 4 out of 10 right, because every negative weight became a large positive one.

## Checking mac4 in gtkWave

We looked at the first `mac4` of image 0 when it reaches Execute.

<img width="641" height="149" alt="tinyml_mac4_waveform" src="https://github.com/user-attachments/assets/6e77a67a-7014-4129-8822-bc6986c3ed31" />


- `PCE = 0xBFC00084`, which is the address of the `mac4` in `mac_loop1`.
- `SrcAE = 0x100B0000` is the first 4 pixels of image 0 (0, 0, 11, 16) and `SrcBE = 0x1DED3300` is the first 4 weights of neuron 0 (0, 51, -19, 29).
- `ALUControlE = 10010` and `ALUResultE = 0xFF` = 255, which matches the example worked out in [Changes to alu.sv](#changes-to-alusv).

## Full program

`TestTinyML` in `verify.cpp` runs `14_tinyml.s` on the full pipelined CPU with the caches, using `tinyml.mem`, and checks that `a0 = 9`.

- The CPU got 9 of the 10 images right, and got image 3 wrong in the same way as `predict_int()` in Python (it guessed 4 instead of 6). So the CPU gives exactly the same answers as the INT8 network in Python.
- All 18 CPU tests on `main` still passed with `mac4` added, so it didn't break any other instruction.

## Performance

`TestTinyMLCycles` and `TestTinyMLSoftCycles` count the cycles from reset until `a0 = 9` for the `mac4` version and the software version.

During the run `a0` is `image * 16 + guess`, which could only be 9 if image 0 was guessed as 9. Image 0 is guessed as 2, so the count only stops at the real end.

<img width="340" height="153" alt="tinyml_cycles" src="https://github.com/user-attachments/assets/96f874b3-ed95-4883-8f56-01845787e180" />


| | Software (`16_tinyml_soft.s`) | `mac4` (`14_tinyml.s`) |
|---|---|---|
| Cycles for 10 images | 767,685 | 31,993 |
| Cycles per image | 76,769 | 3,199 |
| Time for 10 images at 25 MHz | 30.7 ms | 1.28 ms |
| Correct guesses | 9 / 10 | 9 / 10 |
| Speedup | 1x | **24.0x** |

These were measured on the `tinyml` branch. We ran them again after the cache work was merged into `main`.

| Version | Software cycles | `mac4` cycles | Speedup |
|---|---|---|---|
| `tinyml` branch | 767,685 | 31,993 | 24.0x |
| `main` with the instruction cache | 767,820 | 32,098 | 23.9x |
| Final `main` with the instruction cache and L2 | 768,558 | 32,836 | 23.4x |

- Both versions got the same answers every time, so `mac4` only changed the speed.
- After the cache merges both versions got about 850 cycles slower, so the change comes from the memory system and not from `mac4`.

**Why the speedup is so big?**

`mac4` does 4 multiplies at once, but the speedup is much more than 4x. This has two causes. `mac4` replaces 4 multiplies and 3 adds with one instruction, and RV32I has no multiply instruction, so each software multiply is itself a loop of shifts, adds and branches. That comes to about 260 cycles for each group of 4. `mac4` replaces all of that with one instruction that takes one cycle in Execute.

**Where the mac4 cycles go**

Each image has 296 rounds of `mac_loop1` and `mac_loop2` (16 x 16 + 4 x 10). At about 9 cycles each that is 2,664 cycles, which is most of the 3,199 cycles per image. The rest is the code around the loops and the cache misses when new weights are loaded.

## Downsides and limitations

-   **Downside.** The ALU now has 4 extra 8 bit multipliers that are only used by `mac4`. They work out `Dot4` all the time, even when the ALU is doing something else.
-   `mac4` only works for 8 bit numbers. This is fine for our network because `train.py` makes sure every weight and hidden value fits in a byte, but a different network might need more bits.
-   The shift of 6 is written straight into `14_tinyml.s`. If the network is trained again and `train.py` picks a different shift, the `srai` has to be changed by hand.
-   `tinyml.mem` only has 10 test images, because the program and the demo go through all of them. The 95.83% accuracy is from Python on all 360 test images.
-   `main` now also has the M extension, so a software version using `mul` would be a fairer way to compare just the dot product hardware. We only compared against plain RV32I.

**Important.** The whole extension is one new opcode in the control unit and one new case in the ALU. Everything else (the pipeline, forwarding, the caches and the branch predictor) worked with `mac4` without changes, and it made the network 24 times faster.
