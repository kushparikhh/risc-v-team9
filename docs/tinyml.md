# TinyML Digit Classifier and MAC4 Instruction

Branch: [`tinyml`](https://github.com/kushparikhh/risc-v-team9/tree/tinyml) (model, hardware, inference program and demo), merged into `main` in [`46bf7e2`](https://github.com/kushparikhh/risc-v-team9/commit/46bf7e2).

We ran a small neural network for handwritten digit recognition on our CPU, and added a custom instruction, `mac4`, that computes a dot product of four signed 8-bit values in a single cycle. The network classifies 9 of the 10 test images correctly, exactly matching the Python model, and `mac4` makes inference 24.0x faster than the same program using only RV32I instructions.

| Part | Author |
|---|---|
| Training, INT8 quantisation, export of weights and images | Kush |
| `mac4` in the ALU and control unit, ALU tests | Junhao |
| Inference program in assembly, Vbuddy demo | Junhao |
| Cycle benchmark (MAC4 vs software), merge into `main` | Kush |

Demo video: [TinyML on the Vbuddy](

https://github.com/user-attachments/assets/c11d9ac8-324e-48a0-b7f7-6d5ff080835a

)

### Model and quantisation

The model ([`ec6e760`](https://github.com/kushparikhh/risc-v-team9/commit/ec6e760), [`af149be`](https://github.com/kushparikhh/risc-v-team9/commit/af149be)) is trained in `tinyml/train.py` on the scikit-learn 8x8 digits dataset (1,797 images, pixel values 0 to 16), split 80/20 with `random_state=0`. It is an `MLPClassifier` with 64 inputs, one hidden layer of 16 ReLU neurons and 10 outputs, and reaches 95.8% accuracy on the 360 test images in floating point.

The CPU has no floating point, so the network is quantised to integers:

- Each weight matrix is scaled by `127 / max|W|` and rounded, so every weight fits in a signed byte.
- Biases are kept as 32-bit integers on the same scale as their layer's products.
- After the hidden ReLU, the activations are shifted right by 6, chosen from the training set so that every hidden value fits in a signed byte for the second layer. The output bias is rescaled to account for this shift.
- The prediction is the `argmax` of the 10 outputs, so no softmax is needed.

The INT8 model also reaches 95.8% on the test set, so quantisation costs no accuracy. `tinyml/export.py` writes the weights, biases, the first 10 test images and their labels into `tinyml.mem` (1,938 bytes), which is loaded into data memory at `0x10000`. Each neuron's weights are stored contiguously (`W1` is transposed before export), so a word of weights lines up with a word of pixels.

### MAC4 instruction

Almost all of the work in inference is multiply-accumulate. With 8-bit operands, four products fit in one pair of 32-bit registers, so `mac4` treats `rs1` and `rs2` as four signed bytes each and returns the sum of the four products:

```
rd = rs1[7:0]*rs2[7:0] + rs1[15:8]*rs2[15:8] + rs1[23:16]*rs2[23:16] + rs1[31:24]*rs2[31:24]
```

**Encoding.** `mac4` is an R-type instruction in the `custom-0` opcode space reserved by the RISC-V specification for extensions (`opcode = 0001011`, `funct3 = 000`, `funct7 = 0000000`). The GNU assembler has no mnemonic for it, so it is written with the `.insn` directive:

```asm
.insn r 0x0B, 0, 0, a6, a4, a5    # mac4 a6, a4, a5
```

**Decode** ([`a7964fb`](https://github.com/kushparikhh/risc-v-team9/commit/a7964fb)). The control unit recognises opcode `0001011`, sets `RegWrite = 1` and `ALUOp = 2'b11`, and the ALU decoder maps `ALUOp = 2'b11` to `ALUControl = 5'b10010`. All other control signals keep their R-type defaults, so the instruction uses the existing register read, forwarding and write-back paths and needed no changes to the pipeline or hazard unit.

**Datapath** ([`b339469`](https://github.com/kushparikhh/risc-v-team9/commit/b339469)). The ALU forms four 8x8 signed products `P0` to `P3` (16 bits each), sign-extends them to 32 bits and adds them:

```sv
assign P0 = $signed(ALUop1[7:0])   * $signed(ALUop2[7:0]);
...
assign Dot4 = {{16{P0[15]}}, P0} + {{16{P1[15]}}, P1} + {{16{P2[15]}}, P2} + {{16{P3[15]}}, P3};
```

This is combinational, so `mac4` completes in the Execute stage in one cycle, like any other ALU operation. Accumulation into the running sum is done with a normal `add`, which keeps `mac4` a standard two-source, one-destination instruction.

### Inference program

`tb/asm/14_tinyml.s` ([`0ca9abd`](https://github.com/kushparikhh/risc-v-team9/commit/0ca9abd), [`904690f`](https://github.com/kushparikhh/risc-v-team9/commit/904690f)) classifies the 10 test images in turn:

- **Layer 1:** for each of the 16 hidden neurons, start from the bias, then loop 16 times, loading one word of pixels and one word of weights and adding their `mac4` result. Apply ReLU (`bge` against zero), shift right by 6 and store the hidden value as a byte.
- **Layer 2:** for each of the 10 outputs, start from the bias and accumulate the 16 hidden bytes with 4 `mac4` operations. Keep the largest score and its index, which is the predicted digit.
- After each image, `a0 = image * 16 + guess`, which makes each prediction visible in the waveform. When all images are done, `a0` is set to the number of correct guesses.

One image needs 296 `mac4` operations in place of 1,184 scalar multiplies (64 x 16 + 16 x 10).

### Testing

- **ALU unit tests** ([`fd6acce`](https://github.com/kushparikhh/risc-v-team9/commit/fd6acce)): `Mac4Test` checks `0x01010101 . 0x02020202 = 8`, and `Mac4NegativeTest` checks that `0xFF` is treated as -1, giving `-1 x 5 = 0xFFFFFFFB`. Both pass with the 5-bit `ALUControl` on `main`.
- **CPU test** `TestTinyML` in `tb/tests/verify.cpp` runs `14_tinyml.s` on the full pipelined CPU with caches and expects `a0 = 9`. The Python golden model (`predict_int` in `train.py`) also gets 9 of the first 10 test images right, and misclassifies the same image (image 3, a 6 predicted as 4), so the hardware matches the software model bit for bit at the level of the predictions.
- **Vbuddy demo** (`tb/vbuddy/top-tinyml_tb.cpp`, [`74bcf7b`](https://github.com/kushparikhh/risc-v-team9/commit/74bcf7b)): runs the program and, for each image, draws the 8x8 image in the terminal and shows the predicted digit on the Vbuddy; the rotary button steps to the next image. It was first written without hardware access and was then confirmed working on the physical Vbuddy board.

### Results

To measure the benefit of `mac4` ([`17e7f7f`](https://github.com/kushparikhh/risc-v-team9/commit/17e7f7f)), we made a second copy of the program, `tb/asm/16_tinyml_soft.s`, where each `mac4` is replaced by a call to `soft_mac4`, an RV32I-only routine that sign-extends each byte with `slli`/`srai` by 24 and multiplies with a shift-and-add loop. Everything else, including the data and the result, is identical. `TestTinyMLCycles` and `TestTinyMLSoftCycles` count the cycles from reset until `a0 = 9`. This stop condition is safe because the intermediate values of `a0` are `image * 16 + guess`, which is never 9.

| Version | Cycles (10 images) | Cycles per image | Time at 25 MHz | Accuracy | Speed-up |
|---|---|---|---|---|---|
| RV32I software (shift-add multiply) | 767,685 | 76,769 | 30.7 ms | 9/10 | 1.0x |
| Custom `mac4` instruction | 31,993 | 3,199 | 1.28 ms | 9/10 | **24.0x** |

These figures were measured on the `junhao/tinyml` branch before the instruction cache was merged. On the final `main`, with the instruction cache, the counts are 32,098 and 767,820 (23.9x).

The speed-up has two sources: `mac4` replaces four multiplies and three adds with one instruction, and RV32I has no multiply, so each software product is itself a loop of up to 8 iterations. Since `main` now also includes the M extension, a baseline using `mul` would be a fairer comparison of the dot-product hardware alone; we did not measure this.

### Issues encountered

- **ALU control code clash with the M extension** ([`46bf7e2`](https://github.com/kushparikhh/risc-v-team9/commit/46bf7e2)): `mac4` was developed in parallel with Paul's M extension and originally used the 4-bit code `ALUControl = 4'b1010`. The M extension widened `ALUControl` to 5 bits and assigned `5'b01010` to `MUL`, so after a direct merge `mac4` would have executed as `MUL`. During the merge we moved `mac4` to the unused code `5'b10010` in `alu.sv`, `control_unit.sv` and `alu_tb.cpp`, then re-ran all tests.
- **Test numbering clash**: both branches had added a test program numbered 13 (`13_m_extension.s` and `13_tinyml.s`), so the TinyML program was renamed to `14_tinyml.s` and `verify.cpp` updated to match.
- **Hidden layer range**: a hidden value larger than 127 would wrap when stored as a signed byte and corrupt layer 2. The shift of 6 was therefore chosen from the largest hidden activation on the training set rather than fixed by hand, and the output bias was rescaled by the same factor so that the INT8 model matches the floating-point one.
