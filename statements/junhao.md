# Personal Statement: Junhao Liu

## Contributions

- **Single-cycle CPU:** I wrote the register file, the control unit and the data memory, and connected the back half of `top.sv` (`pc_top`, `imem`, sign extend, ALU, data memory and the result mux).
- **L1 data cache integration:** I connected Paul's 2-way data cache to the pipeline. On a miss every stage holds, the flushes are turned off and the branch predictor only updates once per branch. I tested it with 12 unit tests and the `12_cache` CPU test.
- **L1 instruction cache:** I designed, connected and tested a 1 KB 2-way instruction cache with LRU replacement. It reuses the data cache stall, so the hazard unit didn't need changing.
- **TinyML:** Kush trained the network. I added the custom `mac4` instruction to the ALU and control unit, wrote the assembly program that runs the network on our CPU, and made the Vbuddy demo. It gets 9 of the 10 test images right, the same as Python, and is 24x faster than plain RV32I.

## What I Learned

- How a stall really works. It has to hold the whole pipeline, because when I left out any one part of the cache stall, 8 to 11 of our 18 CPU tests failed.
- How a custom instruction goes all the way through a CPU, from the ALU and decoder to the `.insn` line in the assembly, and how much one instruction can speed up a neural network.
- How to build on other people's code. Almost all my work sat on top of a teammate's, so I had to read their code and merge their branches before changing anything.

## Mistakes

- At the start, Kush and I split `top.sv` in half without agreeing where the halves met. When I added mine, there were two control units and leftover placeholder lines, which Kush had to clean up. Later we each worked on our own branches, but `mac4` still ended up with the same ALU code as Paul's `mul`, so we should have agreed shared things like this earlier.
- I left testing too late at first. I wrote my first `mac4` ALU change without a test, so a missing `case` line made it return 0 until I spotted it. For the caches I relied much more on unit tests and gtkWave, which is how I followed the stall cycle by cycle and counted the instruction cache misses.
- I jumped into the instruction cache expecting it to make the CPU faster, without first thinking about how our memory behaves. Our simulated instruction memory already answers in one cycle, so the cache made pdf 45 cycles slower. Thinking it through first would have told me that before I measured it.

## Reflections

Overall, we got a lot more done than I expected, and I'm proud of my part as well as what the team built overall. Most of my work sat on top of someone else's, so I got a lot better at reading other people's code before changing it.

I tried to go past the basic brief, adding an instruction cache and our own `mac4` instruction on top of the data cache. I learnt a lot about testing, and about thinking a design through before jumping in.

If I had more time, I would have probably added a slower main memory so the caches actually show a speed-up, and the Zba instructions I'd planned next. But given the time we had, I'm happy with what I got done.