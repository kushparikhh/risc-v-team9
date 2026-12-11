# Personal Statement: Kush Parikh

## Contributions

- **Single-cycle CPU:** I built and completed the single-cycle CPU, getting the reference pdf and F1 programs running on the Vbuddy.
- **Full RV32I instruction set:** I extended the design to support the full RV32I base instruction set, adding the remaining branches, loads, stores and `auipc`.
- **2-bit branch predictor:** I designed and implemented the 2-bit saturating branch predictor with a branch target buffer, which cut pdf cycles by around 16% on the pipelined CPU.
- **TinyML:** I trained the neural network for digit recognition, quantised it to INT8 and completed the final stage of the TinyML work, including benchmarking the custom `mac4` instruction against plain RV32I software.
- **Planning and repository organisation:** I planned the project with the Gantt chart, allocated tasks across the team, merged feature branches into `main` and kept the repository organised.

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