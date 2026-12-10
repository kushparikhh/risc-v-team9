# L1 instruction cache

We added a 1 KB, 2 way set associative instruction cache between the PC and the instruction memory.

In the Fetch stage, the cache checks if it already holds the 16 byte block that `PCF` is in. On a **hit**, the instruction comes back in the same cycle. On a **miss**, the cache reads the 4 instructions of the block from `imem`, one per cycle, and the whole pipeline waits until the block is in the cache.

| | |
|---|---|
| Size | 1 KB (32 sets x 2 ways x 16 bytes) |
| Block size | 16 bytes (4 instructions) |
| Writes | None, the cache is only read |
| Replacement | The least recently used way in the set |

| PC bits | 31 to 9 | 8 to 4 | 3 to 2 | 1 to 0 |
|---|---|---|---|---|
| Field | Tag (23 bits) | Set (5 bits) | Word in the block (2 bits) | Always 00 |

Before this, `imem` was connected straight to the Fetch stage and gave back the instruction at `PCF` in the same cycle.


| Part | Who |
|---|---|
| Cache module | Junhao |
| Connecting the cache to the pipeline | Junhao |
| Unit tests and CPU test | Junhao |

## Demonstrating the problem

To show why Fetch has to wait, we look at check 4 of our CPU test `15_icache.s`. By then `far1` has been pushed out of the cache by `far3`, so calling it again misses.

```
# 4) far1 was pushed out, so it has to be read from imem again
    jal     ra, far1            # t3 = 10
```

**1. When the PC reaches far1**

- `PCF` is `0xBFC00200`, which is in set 0. Neither way of set 0 holds this block, so `Hit0` and `Hit1` are both 0.
- `InstrF` is still whatever is in way 0 of set 0. In our run this was `0x01E00E93`, which is `li t4, 30` from `far2`, not `addi t3, t3, 5` from `far1`.

**2. What happens if the pipeline doesn't wait**

To show this, we set `ICacheStall` to 0 so the pipeline never waits for the instruction cache, and ran all the CPU tests.

<img width="284" height="326" alt="icache_no_stall" src="https://github.com/user-attachments/assets/60acc6e9-b4c9-4b81-a48a-b92109acf714" />



| Test | Expected `a0` | Without the stall |
|---|---|---|
| `15_icache` | 15 | 0 |
| `1_addi_bne` | 254 | 0 |
| `2_li_add` | 1000 | 0 |
| `5_pdf` | 15363 | 0 |
| `12_cache` | 15 | 1205 |

- 17 of the 18 CPU tests failed.
- Every miss passed the wrong instruction into Decode, so the programs ran instructions from other blocks and gave the wrong answers.

**3. What should happen**

On a miss, Fetch has to wait until the block has been read from `imem`, and every other stage has to stay where it is. Only when `ready` is 1 can `InstrF` go into Decode.

## Finding the block (icache.sv)

This part of the module is used to split the PC and check both ways of the set.

```systemverilog
    assign Tag      = pc[31:9]; 
    assign Set      = pc[8:4];
    assign BlockOff = pc[3:2];

    logic [22:0]  Tag;
    logic [4:0]   Set;
    logic [1:0]   BlockOff;

    logic [31:0]  DataArr [1:0][31:0][3:0];     //[way][set][word]
    logic [22:0]  TagArr  [1:0][31:0];
    logic [31:0]  V0;
    logic [31:0]  V1;
    logic [31:0]  U;                            // least recently used way of each set

    logic         Hit0;
    logic         Hit1;
    logic         Hit;

    assign Hit  = Hit0 | Hit1;
    assign Hit0 = V0[Set] & (TagArr[0][Set] == Tag);
    assign Hit1 = V1[Set] & (TagArr[1][Set] == Tag);
```

-   **STEP 1.** The PC is split into the tag, the set and the word in the block. Instructions are always 4 bytes, so bits 1 and 0 are not used.
-   **STEP 2.** `DataArr` holds 2 ways x 32 sets x 4 words. Each way has its own tags in `TagArr` and its own valid bits in `V0` and `V1`.
-   **STEP 3.** A way hits when its valid bit is 1 and its tag matches. `Hit` is 1 if either way hits.
-   `U` has one bit per set, which says which way was used least recently and should be replaced next.

## Reading a block on a miss

This part of the module is a state machine with 2 states and a counter, used to read the 4 instructions of a missing block.

```systemverilog
    always_ff @(posedge clk, posedge rst)
        if (rst)    current_state <= IDLE;
        else        current_state <= next_state;

    always_comb
        case (current_state)
            IDLE:   if (Hit==1'b0)      next_state = FETCH;
                    else                next_state = current_state;
            FETCH:  if (count==2'd3)    next_state = IDLE;
                    else                next_state = current_state;
            default: next_state = IDLE;
        endcase

    // counter
    always_ff @(posedge clk, posedge rst)
        if (rst)                        count <= 2'b0;
        else if (current_state==IDLE)   count <= 2'b0;
        else if (current_state==FETCH)  count <= count + 2'b1;
```

-   **STEP 1.** In `IDLE`, if the PC misses, the next state is `FETCH`.
-   **STEP 2.** In `FETCH`, `count` goes 0, 1, 2, 3, one word per cycle. When `count` is 3, the last word has been read and the state goes back to `IDLE`.
-   **STEP 3.** In `IDLE`, `count` is held at 0, ready for the next miss.
-   A miss takes 5 cycles (1 to see the miss and 4 to read the words), which is what `MissTakesFiveCyclesTest` checks.
-   All three `always_ff` blocks reset on `posedge rst` as well as the clock, the same as the rest of the CPU.

## The outputs

```systemverilog
    assign ready          = (current_state==IDLE) & Hit;
    assign instr          = Hit1 ? DataArr[1][Set][BlockOff] : DataArr[0][Set][BlockOff];
    assign memory_address = {Tag, Set, count, 2'b00};
```

-   `ready` is only 1 in `IDLE` when the PC hits. This is what tells the pipeline it can move.
-   `instr` is the word from whichever way hit.
-   `memory_address` is the start of the block with `count` as the word number. The block always starts at word 0, so `{Tag, Set, count, 2'b00}` steps through the 4 words in order whatever word the PC was pointing at.

## Filling the block and choosing the way

```systemverilog
    // refill the least recently used way, one word per cycle
    always_ff @(posedge clk)
        if (current_state==FETCH) begin
            DataArr[U[Set]][Set][count] <= memory_read_data;
            if (count==2'd3) TagArr[U[Set]][Set] <= Tag;
            end

    // U starts at 0 and flips after every use, so an empty way is always filled first
    always_ff @(posedge clk, posedge rst)
        if (rst) begin
             V1 <= 32'b0;
            V0 <= 32'b0;
            U  <= 32'b0;
            end
        else if (current_state==FETCH) begin
            if (count==2'd3) begin
                if (U[Set]==1'b0) V0[Set] <= 1'b1;
                else              V1[Set] <= 1'b1;
                U[Set] <= ~U[Set];
                end
            end

        else if (Hit1==1'b1) U[Set] <= 1'b0;
        else if (Hit0==1'b1) U[Set] <= 1'b1;
```

-   **STEP 1.** In `FETCH`, each word from `imem` is written into way `U[Set]` at word `count`.
-   **STEP 2.** With the last word, the tag is written and that way's valid bit is set, so the next cycle hits.
-   **STEP 3.** After a fill, `U[Set]` flips, so the other way becomes the next one to replace.
-   **STEP 4.** On a hit, `U[Set]` is set to the way that did not hit, so the block that was just used is kept.
-   Reset sets every valid bit and every `U` bit to 0. `U` starts at 0 and flips after the first fill, so an empty way is always filled before anything is replaced.


# Connecting the cache to the pipeline

## Changes to top.sv

We put the cache between `PCF` and `imem`.

```systemverilog
        //Instruction cache, imem is only read through it on a miss
    icache icache_inst (
        .clk(clk),
        .rst(rst),
        .pc(PCF),
        .instr(InstrF),
        .ready(ICacheReady),
        .memory_address(IMemA),
        .memory_read_data(IMemRD)
    );

    imem imem_inst (
        .pc(IMemA),
        .instr(IMemRD)
    );

    assign ICacheStall = ~ICacheReady;
```

```systemverilog
        .CacheStall(CacheStall | ICacheStall),
```

-   The cache takes `PCF` and gives `InstrF`, the same signals that `imem` used before, so the rest of Fetch and the IF/ID register didn't change.
-   `imem` now gets its address from the cache, so it is only read while a block is being fetched.
-   `ICacheStall` is 1 whenever the cache is not ready, and it is joined with the data cache's `CacheStall` going into the hazard unit.

## Why hazard_unit.sv didn't need changing

-   The data cache already added a `CacheStall` input that holds every stage from the PC to MEM/WB and turns off the flushes. An instruction cache miss needs exactly the same thing, so we only had to join `ICacheStall` to it in `top.sv`.
-   While the pipeline is held, `StallF` keeps `PCF` the same, so the cache keeps looking up the same PC until the block has arrived.
-   The pipeline registers already had their `en` inputs from the data cache work, so they didn't need changing either.


# Testing the instruction cache

## Unit tests

We wrote 7 tests for the cache on its own in `icache_tb.cpp`. The testbench models `imem` so that every word holds its own address, which makes it easy to check the right instruction came back.

<img width="334" height="129" alt="icache_unit_tests" src="https://github.com/user-attachments/assets/8baf89b4-c39f-430e-8602-c26e7f746aab" />


| Test | What it checks |
|---|---|
| `ColdMissNotReadyTest` | An empty cache is not ready after reset |
| `MissTakesFiveCyclesTest` | A miss waits 5 cycles, then gives the right instruction |
| `RefillWholeBlockTest` | A miss on the last word of a block still reads the block from word 0 to word 3, and then every word hits |
| `StraightLineCodeTest` | 8 instructions in a row across 2 blocks only miss twice (10 cycles of waiting in total) |
| `TwoWaysTest` | Two blocks in the same set both stay cached |
| `LruEvictionTest` | A third block in the set replaces the least recently used one |
| `ResetEmptiesCacheTest` | Reset clears every valid bit |

- All 7 tests passed.

## Checking that the unit tests catch mistakes

To check the LRU test works, we removed the two lines that update `U` on a hit and ran the unit tests again.

<img width="349" height="205" alt="icache_lru_check" src="https://github.com/user-attachments/assets/3238a5b5-a27e-439f-9316-92773959bc83" />


- `LruEvictionTest` failed. Block A was fetched, then B, then A again, so B should have been replaced. Without the update, A was replaced instead, so fetching A again took 5 cycles instead of 0.
- The other 6 tests still passed, so this test is the one that checks the LRU.

## 15_icache.s on the CPU

`15_icache.s` checks the cache inside the full pipeline. `far1`, `far2` and `far3` are placed `0x200` apart, so they all go in set 0 with the start of the program, which only has 2 ways. Each check adds a different power of 2 to `a0`, so a final value of 15 means all 4 passed.

| Check | What it does | Adds |
|---|---|---|
| 1 | A loop runs 7 times. It misses the first time round and hits after that | 1 |
| 2 | `jal` to `far1`, which is not in the cache yet | 2 |
| 3 | `jal` to `far2` and then `far3`, so `far3` pushes `far1` out of set 0 | 4 |
| 4 | `jal` to `far1` again, which has to be read from `imem` again | 8 |

<img width="308" height="64" alt="icache_cpu_tests" src="https://github.com/user-attachments/assets/088bf81f-bfdf-4fde-b452-8bbdb1356400" />


- `TestICache` passed with `a0 = 15`.
- In the waveform, the cache missed 11 times. It missed once for each of the 6 blocks of the main program, once for the block just after it, once each for `far1`, `far2` and `far3`, and a second time for `far1` in check 4, which shows it really was pushed out.
- All 18 CPU tests on `main` passed with the cache in place.

## A miss in gtkWave

We looked at check 4, where `far1` is called again after being pushed out.

<img width="838" height="140" alt="icache_miss_waveform" src="https://github.com/user-attachments/assets/12d64082-84b9-45c6-9777-699a2f3f8026" />


- At time 230, `PCF` is `0xBFC00054` and hits in way 0 (`Hit0 = 1`).
- At time 232, the `jal` sends `PCF` to `0xBFC00200`. Both `Hit0` and `Hit1` are 0 and `ICacheStall` goes to 1. `InstrF` shows `0x01E00E93` (`li t4, 30` from `far2`), which is why the pipeline must not take it.
- From time 234 the state is `FETCH` (1), and `count` goes from 0 to 3 while `IMemA` steps through `0xBFC00200`, `0xBFC00204`, `0xBFC00208` and `0xBFC0020C`.
- At time 242, `Hit0` is 1, `ICacheStall` goes back to 0 and `InstrF` is `0x005E0E13`, which is `addi t3, t3, 5` from `far1`. At time 244 this instruction moves into Decode.
- The miss took 5 cycles, the same as in the unit test.


# Performance

We ran the reference `pdf` program with `gaussian.mem` and counted the cycles until `a0` reaches 15363.

| CPU version | Cycles |
|---|---|
| With the L1 data cache | 161,598 |
| With the L1 data cache and the L1 instruction cache | 161,643 |

- Adding the instruction cache added 45 cycles.
- In the waveform the instruction cache missed 9 times, and 9 misses x 5 cycles = 45 cycles.
- The `pdf` program is 32 instructions, which is 8 blocks. Each of those blocks missed once, plus the block at `0xBFC00080` just after the last instruction, which Fetch reads once before the final branch is taken.
- The whole program fits in the cache, so after each block has been read once every fetch hits, even though the program runs for over 160,000 cycles.
- In our simulation `imem` answers in the same cycle, so a hit is no faster than before, and the only change is the 45 cycles of first time misses.
