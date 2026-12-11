# Personal Statement: Paul Wodi

## Contributions

- **Single-cycle CPU:** I wrote the instruction memory and the immediate generator, and unit tests for both.
- **L1 data cache:** I designed and implemented a 4 KB, 2-way set-associative data cache with LRU replacement and write-through stores. I wrote unit tests for hits, misses, refills and all load and store widths. Junhao connected it to the pipeline.
- **L2 data cache:** I added an 8 KB, 4-way set-associative L2 cache with tree-based pseudo-LRU replacement. I changed L1 to use `memory_req` and `memory_ready` so it could wait for L2, connected both caches in `top.sv`, and wrote the L2 unit testbench, covering hits, misses, stores, associativity and pseudo-LRU replacement. The final CPU took 5,862 more cycles (3.6%) than the earlier version with both L1 caches. Our simulated memory already answers in one cycle, so L2 adds overhead rather than providing a speed-up.
- **M extension:** I implemented all eight RV32M instructions, including division by zero and signed overflow. I updated the ALU and control unit, wrote unit tests and an assembly test (`a0 = 255` when all eight pass), then ported it from the single-cycle CPU onto the pipelined CPU with the cache.
- **Documentation:** I wrote the docs pages for the L2 cache and the M extension.

## What I Learned

- This was my first time working on a shared codebase. I became much more confident with Git branches, pull requests and merge conflicts, and I learned why branches need to be kept up to date when several people change the same files.
- I learned how caches work in practice: set associativity, replacement policies, and how the pipeline has to stall while a miss is handled. Adding L2 showed me that a module's interface has to allow for the behaviour of whatever it is connected to.
- The M extension taught me how signed and unsigned multiplication and division work in hardware, and how a new instruction passes through the decoder and a pipeline.
- Passing tests aren't enough on their own. The tests have to cover the right cases, and the build has to be reliable so that you are testing the latest code.

## Mistakes

- When I changed L1 to use `memory_ready`, 11 of the 12 existing unit tests failed. I had updated the RTL but not the testbench, which needed to drive the new signal. I should have checked everything that depended on the interface before changing it.
- I wrote the M extension on the single-cycle CPU while my teammates built the pipeline and caches on other branches. Combining them caused conflicts in `control_unit.sv` and `top.sv`, and I had to keep the pipeline changes and make `ALUControl` 5 bits throughout. Junhao's `mac4` also ended up with the same ALU code as my `mul`, which Kush had to sort out in the merge. We should have agreed on shared things like ALU codes, and merged more often.
- Our test script `doit.sh` could carry on after a compilation failure and run an old executable. I fixed it, but I should have checked it earlier instead of assuming a PASS meant the latest code worked.

## Reflections

I learned more than I expected, especially about SystemVerilog, computer architecture and working in a team. I'm pleased to have built both data cache levels and the M extension, but fixing the integration problems taught me as much as writing the modules.

The brief warned that a cache could slow our CPU down, because the simulated memory responds in one cycle. Our results showed this: the final CPU takes more cycles than the version with only the L1 caches. It helped me see why real processors need caches, rather than assuming they always speed things up.

If I did this again, I would agree interfaces with my teammates earlier, keep my branches up to date and plan my testing before changing code. With more time, I would add a slower memory model to show the benefit of the caches, and (with more time) add a slower memory model to demonstrate the benefit of the caches, and investigate a multi-cycle divider to reduce the critical path.