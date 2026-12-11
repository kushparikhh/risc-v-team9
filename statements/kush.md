# Personal Statement: Kush Parikh

## Contributions

**Single-cycle CPU**
- Led the integration of the single-cycle CPU, wiring the team's ALU, register file, control unit and memories into a top-level design based on the Harris & Harris datapath.
- Got the reference `pdf` program running correctly on all three data sets (gaussian, noisy, triangle) and the F1 lights program running on the Vbuddy, and filmed the demos.

**Full RV32I instruction set**
- Extended the CPU from the Lab 4 subset to the full RV32I base ISA, adding every remaining branch (`bne`, `blt`, `bge`, `bltu`, `bgeu`), all load and store widths (byte, half and word, signed and unsigned) and `auipc`.
- Updated the control unit, ALU and data memory to support them, and wrote CPU-level test programs to verify each new instruction.

**2-bit branch predictor**
- Designed and implemented a dynamic branch predictor: a 16-entry branch target buffer with a 2-bit saturating counter per entry, predicting in Fetch and updating in Execute.
- Integrated it into the 5-stage pipeline, adding prediction bits to the pipeline registers and a new PC path to recover from mispredictions.
- Wrote a unit testbench (6/6 pass) and a cycle-count test. On `pdf` it cut cycles from 187,448 to 155,718 (16.9% fewer) on the pipeline, and by 15.9% on the final CPU.

**TinyML**
- Trained a 64-16-10 neural network on the 8x8 handwritten digits dataset, reaching 95.8% test accuracy.
- Quantised it to INT8 (8-bit weights, 32-bit biases, shift-based rescaling between layers) with no loss in accuracy, and wrote an integer golden model to check the hardware against.
- Exported the weights and test images to memory files for the CPU, and benchmarked the custom `mac4` instruction against a pure RV32I software version: 31,993 vs 767,685 cycles, a 24x speed-up, with all 16 test images classified correctly.

**Planning and repository organisation**
- Planned the project on a shared Gantt chart, broke the brief into tasks and allocated them across the team, and kept a progress tracker updated throughout.
- Merged the TinyML, instruction cache and L2 cache branches into `main`, resolving conflicts such as the clash between the `mac4` and `mul` ALU codes. Ran the full regression after each merge so `main` always passed every test.
- Wrote the README, the performance comparison and the docs pages, and reorganised the repository branches before submission.

## What I Learned

- I became much more confident using GitHub and the Linux terminal, from branching and merging to resolving conflicts and running builds.
- I learned far more about instruction set architecture, and how each RISC-V instruction is actually carried out in hardware.
- The extensions gave me the chance to research machine learning in a hardware setting, and to see how a custom instruction can speed up neural network inference.

## Mistakes

- We ran into several merge conflicts on GitHub, which were time consuming to resolve. Merging smaller changes more often would have avoided most of them.
- At the start I jumped straight into writing code instead of planning the design first, which meant reworking some parts later.
- Communication within the group could have been better, especially around who was changing which shared files.

## Reflections

This was a fascinating project, with so much scope to take the CPU in different directions. Next time I would plan the design properly before coding, agree clearer rules for branching and merging, and check in with the team more regularly. Overall it improved my critical thinking and my ability to solve problems in a team project setting.
