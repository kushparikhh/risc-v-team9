# **Quick Access**


[L1 data cache](#l1-data-cache)

[Connecting the cache to the pipeline](#connecting-the-cache-to-the-pipeline)

[Testing the data cache](#testing-the-data-cache)

[Performance](#performance)



# L1 data cache

We added a 4 KB, 2 way set associative data cache between the Memory stage of our pipeline and the data memory.

When a load or store reaches the Memory stage, the cache checks if it already holds the 16 byte block that the address is in. On a **hit**, a load gets its data back in the same cycle, so the pipeline carries on as normal. On a **miss**, the cache reads the whole block from memory one word at a time, and the whole pipeline waits until the load can finish.

| | |
|---|---|
| Size | 4 KB (128 sets x 2 ways x 16 bytes) |
| Block size | 16 bytes (4 words) |
| Stores | Write through, so every store also goes to memory. A store that misses is not added to the cache. |
| Replacement | The least recently used way in the set |

| Address bits | 31 to 11 | 10 to 4 | 3 to 0 |
|---|---|---|---|
| Field | Tag (21 bits) | Set (7 bits) | Byte in the block (4 bits) |

Before this, `data_mem` was connected straight to the Memory stage and every load finished in one cycle, so the pipeline never had to wait for memory. On the final `main`, the L1 data cache reads from the L2 cache, and the L2 reads from `data_mem`.

This was done on the branch [`data-cache`](https://github.com/kushparikhh/risc-v-team9/tree/data-cache), which was merged into `main`.

| Part | Who |
|---|---|
| Cache module | Paul |
| Stalling the pipeline on a miss | Junhao |
| Connecting the cache to the pipeline | Junhao |
| Unit tests and CPU test | Junhao |
| Connecting the L1 to the L2 | Paul |

## Demonstrating the problem

To show why the pipeline has to wait, we look at the first two checks of our CPU test `12_cache.s`.

```
    lui     t3, 0x10            # t3 = 0x10000
    addi    t0, zero, 9
    sw      t0, 0(t3)           # put 9 in memory

# 1) first load misses
    lw      t1, 0(t3)           # should be 9
    bne     t1, t0, skip1
    addi    a0, a0, 1
skip1:

# 2) same address again should hit now
    lw      t1, 0(t3)
    bne     t1, t0, skip2
    addi    a0, a0, 2
skip2:
```

**1. When the first load reaches Memory**

- The cache is empty, so the load misses. `ready` is 0 and `read_data` is 0.
- The cache needs to read the 4 words of the block at `0x10000` before it can give back the 9.

**2. What happens if the pipeline doesn't wait**

To show this, we set `CacheStall` to 0 so the pipeline never waits, and ran all the CPU tests.

<img width="295" height="262" alt="dcache_no_stall" src="https://github.com/user-attachments/assets/6b3ac83e-1344-4951-8c8d-8e0536bedd18" />

| Test | Expected `a0` | Without the stall |
|---|---|---|
| `12_cache` | 15 | 12 |
| `5_pdf` | 15363 | 3003 |
| `7_load_stores` | 63 | 60 |
| `10_load_use` | 38 | 11 |
| `14_tinyml` | 9 | 8 |

- 8 of the 18 CPU tests failed.
- In `12_cache`, 12 is 4 + 8, so checks 1 and 2 both failed. The first load left the Memory stage before the block had arrived, so it wrote 0 into `t1` instead of 9.
- The second load reached Memory while the cache was still reading the block, so it got 0 as well.

**3. What should happen**

The load has to stay in Memory until `ready` is 1. Every instruction behind it has to stay where it is, and the instruction in front of it (in Writeback) also has to stay, so the pipeline carries on from exactly the same place once the block has arrived.

## Finding the block (data_cache.sv)

This part of the module is used to split the address and check both ways of the set.

```systemverilog
    assign tag = address[31:11];
    assign set_index = address[10:4];
    assign byte_offset = address[3:0];

    logic [127:0] cache_data [0:127][0:1];
    logic [20:0] cache_tag [0:127][0:1];
    logic [127:0][1:0] cache_valid;

    logic hit_way0;
    logic hit_way1;

    assign hit_way0 = cache_valid[set_index][0] && tag == cache_tag[set_index][0];
    assign hit_way1 = cache_valid[set_index][1] && tag == cache_tag[set_index][1];

    logic cache_hit;
    assign cache_hit = hit_way0 || hit_way1;
```

-   **STEP 1.** The address is split into the tag, the set and the byte in the block, as shown in the table at the top.
-   **STEP 2.** Each set has 2 ways, and each way stores a whole 128 bit block, its tag and a valid bit.
-   **STEP 3.** A way hits when its valid bit is 1 and its tag matches. If either way hits, `cache_hit` is 1.

## Reading on a hit

This part of the module is used to pick the right word, half word or byte out of the block.

```systemverilog
    assign selected_word = selected_line[(8 * byte_offset) +: 32];
    assign selected_byte = selected_line[(8 * byte_offset) +: 8];
    assign selected_halfword = selected_line[(8 * byte_offset) +: 16];
```

```systemverilog
        if (cache_hit) begin
            case (funct3)
                3'b000: begin
                    read_data = signed_byte;
                end
                3'b001: begin
                    read_data = signed_halfword;
                end
                3'b010: begin
                    read_data = selected_word;
                end
                3'b100: begin
                    read_data = unsigned_byte;
                end
                3'b101: begin
                    read_data = unsigned_halfword;
                end
                default: read_data = 32'b0;
            endcase
        end
```

-   `selected_line` is the block from whichever way hit. The byte offset times 8 gives the bit where the data starts, and `+:` takes 32, 16 or 8 bits from there.
-   `funct3` comes from the load, so `lb` and `lh` are sign extended and `lbu` and `lhu` are padded with zeros.
-   This is all combinational, so on a hit the data is ready in the same cycle as the load reaches Memory.

## Reading a block on a miss

This part of the module is a state machine with 3 states, used to read a missing block from memory.

```systemverilog
                    // Read miss: start fetching a cache line
                    else if (req && !cache_hit) begin
                        refill_base_addr <= line_address;
                        refill_tag <= tag;
                        refill_set <= set_index;
                        word_index <= 2'b00;
                        state <= REFILL;
                    end
                end

                REFILL: begin

                    if (memory_ready) begin
                        // Store the current 32-bit memory word
                        refill_line[(word_index * 32) +: 32]
                            <= memory_read_data;

                        if (word_index == 2'd3)
                            state <= INSTALL;
                        else
                            word_index <= word_index + 2'd1;
                    end
                end

                INSTALL: begin
                    // Install the completed cache line
                    cache_data[refill_set][victim_way] <= refill_line;
                    cache_tag[refill_set][victim_way] <= refill_tag;
                    cache_valid[refill_set][victim_way] <= 1'b1;

                    // Other way becomes least recently used
                    lru[refill_set] <= ~victim_way;

                    state <= IDLE;
                end
```

-   **STEP 1.** In `IDLE`, a load that misses saves the start address of its block, its tag and its set, and moves to `REFILL`.
-   **STEP 2.** In `REFILL`, the cache asks memory for one word at a time. Each word is put into `refill_line` when `memory_ready` is 1. After the 4th word it moves to `INSTALL`.
-   **STEP 3.** In `INSTALL`, the whole block is written into the chosen way with its tag, and its valid bit is set. The state goes back to `IDLE`.
-   **STEP 4.** The load is still in Memory, so in `IDLE` it now hits and gets its data.
-   With memory that answers straight away, this takes 6 cycles (1 to see the miss, 4 to read the words and 1 to install the block), which is what `MissTakesSixCyclesTest` checks.

## Choosing which way to replace

This part of the module is used to pick the way that a new block goes into.

```systemverilog
    always_comb begin
        if (!cache_valid[refill_set][0]) begin
            victim_way = 1'b0;
        end
        else if (!cache_valid[refill_set][1]) begin
            victim_way = 1'b1;
        end
        else begin
            victim_way = lru[refill_set];
        end
    end
```

-   An empty way is always filled first.
-   If both ways are full, `lru` says which way was used least recently, and that block is replaced.
-   Every hit sets `lru` to the other way, so the block that was just used is kept.

## Stores and the ready signal

```systemverilog
    assign ready = (state == IDLE) && req && (write_enable ? memory_ready : cache_hit);

    assign memory_req = (state == REFILL) || ((state == IDLE) && req && write_enable);
```

-   A store always goes to memory. If the block is in the cache, the stored bytes are also written into the cache, so the next load of that address still hits with the new value.
-   A store that misses only goes to memory and doesn't bring the block into the cache.
-   For a load, `ready` is 1 when it hits. For a store, `ready` is 1 when memory has taken the write.


# Connecting the cache to the pipeline

To make the whole pipeline wait on a miss, every pipeline register needed a way to hold its values, the hazard unit needed new stall signals, and `top.sv` needed to send loads and stores through the cache.

## Changes to the pipeline registers

The only change to the ID/EX, EX/MEM and MEM/WB registers was an `en` input. The IF/ID register already had one for the load use stall.

```systemverilog
    input logic en,  //StallE in top.sv, when equal to 0 register holds its current values (stalls)
```

```systemverilog
        else if(en)begin
```

-   When `en` is 1, the register copies its inputs on the clock edge like before.
-   When `en` is 0, it keeps its old values, so the instruction in that stage stays where it is.

## Changes to hazard_unit.sv

We added a `CacheStall` input and 3 new stall outputs.

```systemverilog
    assign StallF = lwStall | CacheStall; //Hold PC
    assign StallD = lwStall | CacheStall; //Hold IF/ID
    assign StallE = CacheStall;  //Hold ID/EX while cache fetches a block
    assign StallM = CacheStall;  //Hold EX/MEM so the load stays in memory
    assign StallW = CacheStall;  //Hold MEM/WB so forwarding from Writeback remains valid
    assign FlushD = (PCSrcE != 2'b00) & ~CacheStall; //Taken branch/jump, therefore clear instruction in Decode
    assign FlushE = (lwStall || (PCSrcE != 2'b00)) & ~CacheStall; //NOP (no operation) into Execute on stall or taken branch/jump
```

-   **STEP 1.** While `CacheStall` is 1, every stage is held, from the PC all the way to MEM/WB. Nothing moves until the cache is ready.
-   **STEP 2.** `StallW` holds MEM/WB as well, so the instruction in Writeback stays there. Its result can still be forwarded to the instruction in Execute when the pipeline starts again.
-   **STEP 3.** Both flushes are turned off while the cache is stalling. In the ID/EX register, `flush` is checked before `en`, so a flush would win over the stall. Without `& ~CacheStall`, a taken branch in Execute would flush ID/EX and wipe itself out before the PC was allowed to change. Once the stall ends, the flush happens as normal.

## Changes to top.sv

We replaced the direct connection to `data_mem` with the cache.

```systemverilog
    //Check if the instruction in Memory is a load
    assign MemReadM = (ResultSrcM == 2'b01);

    //Send a request for any load or store and stall until ready
    assign CacheReq   = MemReadM | MemWriteM;
    assign CacheStall = CacheReq & ~CacheReady;
```

-   A load is any instruction with `ResultSrcM = 01`, because those are the only ones that write back data from memory.
-   The cache gets a request for every load and store. `CacheStall` is 1 while there is a request and the cache isn't ready, so the pipeline only waits while the cache is waiting for memory.
-   The cache uses the same address, store data and size signals that `data_mem` used before.

We also stopped the branch predictor from learning more than once while the pipeline is held.

```systemverilog
        .update_en(BranchE & ~StallE),
```

-   A branch in Execute stays there for every cycle of a stall. Without `& ~StallE`, its 2 bit counter would be updated once per stalled cycle instead of once.

## Why each change is needed

To check that each part of the stall is needed, we removed them one at a time and ran all the CPU tests again.


<img width="287" height="263" alt="dcache_flush_check" src="https://github.com/user-attachments/assets/7c8b55f4-cc56-4155-a264-761fce3bbf9e" />


<img width="296" height="338" alt="dcache_stallw_check" src="https://github.com/user-attachments/assets/2ce20de1-8b4b-4e4d-a3fa-5b8e551b731a" />


| What we removed | CPU tests failed | `12_cache` result (expected 15) |
|---|---|---|
| `CacheStall` (set to 0) | 8 of 18 | 12 |
| `& ~CacheStall` on both flushes | 8 of 18 | 115 |
| `StallW` (MEM/WB always enabled) | 11 of 18 | 11 |

- Without the flush guard, `12_cache` gave 115, which is 15 + 100. One of the `+100` instructions after the branch in check 4 ran, because the branch wiped itself out during the stall.
- Without `StallW`, `12_cache` gave 11, which is 4 less than 15, so check 3 failed. That check needs `t2` forwarded from Writeback during the stall, and the value had already left Writeback.


# Testing the data cache

## Unit tests

We wrote 12 tests for the cache on its own. The testbench models memory so that every word holds its own address, which makes it easy to check that the right word came back.

<img width="367" height="193" alt="dcache_unit_tests" src="https://github.com/user-attachments/assets/813154a7-ac59-4905-aab3-583eb54a44bc" />


| Test | What it checks |
|---|---|
| `ColdMissNotReadyTest` | An empty cache is not ready for the first load |
| `MissTakesSixCyclesTest` | A miss waits 6 cycles, then gives the right word |
| `HitIsReadyTest` | After a miss, every word in that block hits |
| `LbSignExtendsTest` | `lb` copies the top bit of the byte into the upper 24 bits |
| `LbuZeroExtendsTest` | `lbu` pads the byte with zeros |
| `LhSignExtendsTest` | `lh` copies the top bit of the half word into the upper 16 bits |
| `StoreHitWriteThroughTest` | A store hit goes to memory straight away and also updates the cache |
| `ByteStoreHitTest` | `sb` on a hit only changes one byte of the cached word |
| `StoreMissNoAllocateTest` | A store miss only goes to memory, so the next load still misses |
| `TwoWaysTest` | Two blocks in the same set both stay cached |
| `LruEvictionTest` | A third block in the set replaces the least recently used one |
| `ResetEmptiesCacheTest` | Reset clears every valid bit |

- All 12 tests passed.

## Checking that the unit tests catch mistakes

To check the LRU test works, we removed the lines that update `lru` on a load hit and ran the unit tests again.

<img width="351" height="268" alt="dcache_lru_check" src="https://github.com/user-attachments/assets/5b73ba01-5f1d-4236-ab7b-08d099cce685" />


- `LruEvictionTest` failed. Block A was loaded, then B, then A again, so B should have been replaced. Without the update, A was replaced instead, so loading A again took 6 cycles instead of 0.
- The other 11 tests still passed, so this test is the one that checks the LRU.

## 12_cache.s on the CPU

`12_cache.s` checks the cache inside the full pipeline. Each check adds a different power of 2 to `a0`, so a final value of 15 means all 4 passed.

| Check | What it does | Adds |
|---|---|---|
| 1 | The first load of `0x10000` misses and still gives 9 | 1 |
| 2 | The same address again hits and gives 9 | 2 |
| 3 | A load misses while the next instruction needs `t2` forwarded from Writeback | 4 |
| 4 | A load misses just before a taken branch, and the two `+100` instructions after the branch must not run | 8 |

<img width="318" height="77" alt="dcache_cpu_tests" src="https://github.com/user-attachments/assets/7755e03b-6c6b-410b-afa7-af101d4b7b12" />


- `TestCache` passed with `a0 = 15`.
- All 18 CPU tests on `main` passed with the cache in place.

## A miss in gtkWave

We looked at the first two loads of `12_cache.s` in gtkWave.

<img width="852" height="154" alt="dcache_miss_waveform" src="https://github.com/user-attachments/assets/df8b7cd0-3817-4896-ac78-b85c947125b8" />


- At time 50, the `sw` reaches Memory. It writes through to memory and `CacheReady` is 1 straight away, so there is no stall.
- At time 52, the first `lw` of `0x10000` reaches Memory and misses. `CacheStall` goes to 1 and stays there until time 74.
- During the stall the state goes to `REFILL` (1), and `memory_address` steps through `0x10000`, `0x10004`, `0x10008` and `0x1000C`. Then the state goes to `INSTALL` (2).
- At time 76 the load hits, `ReadDataM = 9` and the pipeline moves again. On `main` this miss took 12 cycles instead of 6, because the L2 cache also missed and had to read the block from `data_mem` first.
- At time 94 the second `lw` of `0x10000` hits straight away with `ReadDataM = 9`, and `CacheStall` stays 0.


# Performance

We ran the reference `pdf` program with `gaussian.mem` and counted the cycles until `a0` reaches 15363.

| CPU version | Cycles |
|---|---|
| Pipeline with the branch predictor | 155,718 |
| With the L1 data cache | 161,598 |

- Adding the data cache added 5,880 cycles (3.8% more).
- In the waveform the data cache missed 980 times, and each miss held the pipeline for 6 cycles. 980 x 6 = 5,880, which is exactly the number of cycles that were added.
- In our simulation `data_mem` answers in the same cycle, so a hit is no faster than before, and every miss adds stall cycles while the block is read. This is why the number of cycles went up.
- `pdf` still gave the right answer of 15363 with the cache.
