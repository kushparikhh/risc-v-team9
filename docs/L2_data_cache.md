# L2 data cache

Branch: [`l2-cache`](https://github.com/kushparikhh/risc-v-team9/tree/l2-cache) (implementation commit [`02ca0f3`](https://github.com/kushparikhh/risc-v-team9/commit/02ca0f337)), merged into `main` in [`669349a`](https://github.com/kushparikhh/risc-v-team9/commit/669349adb).

I added an 8 KB, 4 way set associative L2 cache between the L1 data cache and the data memory. On an L1 miss, the L1 now asks the L2 for the block. If the L2 has the block (hit), it returns the requested word to the L1. If not (miss), the L2 first reads the block from data_mem.

| | |
|---|---|
| Size | 8 KB (128 sets x 4 ways x 16 bytes) |
| Block size | 16 bytes (4 words), the same as the L1 |
| Stores | Write through, so every store also goes to memory. A store that misses is not added to the cache. |
| Replacement | Tree-based pseudo-LRU (3 bits per set) |

| Address bits | 31 to 11 | 10 to 4 | 3 to 0 |
|---|---|---|---|
| Field | Tag (21 bits) | Set (7 bits) | Byte in the block (4 bits) |

The L2 has the same number of sets as the L1 but twice the ways, so 4 blocks that map to the same set can all stay cached, where the L1 can only keep 2.

I wrote the L2 module and its unit tests, changed the L1 so it can wait for the L2, and connected the two in `top.sv`.

## Finding the block (l2_cache.sv)

This part of the module is used to check all 4 ways of the set.

```systemverilog
        for (int w = 0; w < NUM_WAYS; w++) begin
            way_hit[w] = cache_valid[set_index][w] && (cache_tag[set_index][w] == tag);

            if (way_hit[w])
                hit_way = WAY_BITS'(w);
        end
```

```systemverilog
    assign cache_hit = |way_hit;
```

-   A way hits when its valid bit is 1 and its tag matches. If any way hits, `cache_hit` is 1.
-   `hit_way` is the number of the matching way, which is used to pick the block.
-   The L2 always returns a whole 32 bit word. Picking out bytes and half words, and sign extension, are still done by the L1.

## Reading a block on a miss

The state machine has the same 3 states as the L1's.

```systemverilog
                REFILL: begin
                    // Store one 32-bit word from main memory
                    refill_line[(word_index * 32) +: 32] <= memory_read_data;

                    if (word_index == WORD_INDEX_BITS'(WORDS_PER_LINE - 1))
                        state <= INSTALL;
                    else
                        word_index <= word_index + 1'b1;
                end
```

-   **STEP 1.** In `IDLE`, a load that misses saves the block's start address, tag, set and the way to replace, and moves to `REFILL`.
-   **STEP 2.** In `REFILL`, one word is read from `data_mem` per cycle. There is no `ready` signal from memory because `data_mem` answers straight away.
-   **STEP 3.** In `INSTALL`, the block, tag and valid bit are written, and the state goes back to `IDLE`, where the load now hits.
-   A miss takes 6 cycles (1 to see the miss, 4 to read the words and 1 to install the block).

## Choosing which way to replace

The L1 only needs 1 LRU bit per set to choose between 2 ways. Tracking the exact order of 4 ways needs more logic, so I used tree-based pseudo-LRU. Bit 2 picks a pair of ways, and bit 1 or bit 0 picks a way inside that pair.

```text
                plru[2]
              0/      \1
         plru[1]      plru[0]
         0/   \1      0/   \1
      Way 0  Way 1  Way 2  Way 3
```

```systemverilog
        else if (plru[set_index][2] == 1'b0) begin
            // Left half: ways 0 and 1
            victim_way = plru[set_index][1] ? 2'd1 : 2'd0;
        end
        else begin
            // Right half: ways 2 and 3
            victim_way = plru[set_index][0] ? 2'd3 : 2'd2;
        end
```

-   An empty way is always filled first.
-   On every hit and every fill, the bits on the path to that way are updated to point **away** from it.
-   This is only an approximation of LRU. If blocks A, B, C and D are loaded and then A is used again, true LRU would replace B, but the tree replaces C.

## Stores and the ready signal

```systemverilog
    assign ready = (state == IDLE) && req && (write_enable || cache_hit);

    assign memory_write_enable = !rst && (state == IDLE) && req && write_enable;
```

-   A store always goes to `data_mem`. On a hit, the stored byte, half word or word is also written into the cached block.
-   A store that misses doesn't bring the block into the cache.
-   For a load, `ready` is 1 when it hits. For a store, `ready` is 1 straight away, because `data_mem` takes the write on the next clock edge.


# Connecting the L2 to the L1

Before this, the L1 assumed memory answered straight away and saved a word every cycle. With the L2 in between, a word can take several cycles, so I added a request/ready handshake with two new signals, `memory_req` and `memory_ready`.

```systemverilog
                REFILL: begin
                    if (memory_ready) begin
                        refill_line[(word_index * 32) +: 32]
                            <= memory_read_data;

                        if (word_index == 2'd3)
                            state <= INSTALL;
                        else
                            word_index <= word_index + 2'd1;
                    end
                end
```

-   The L1 now only saves a word and moves to the next one when `memory_ready` is 1.
-   While the L2 is reading from `data_mem`, `word_index` doesn't change, so the L1 keeps asking for the same address.
-   In `top.sv`, the L1's memory side now goes to `l2_cache`, and the L2's memory side goes to `data_mem`.
-   The pipeline didn't need changing. The L1 keeps `ready` at 0 until it has the block, so the existing `CacheStall` covers both caches.

| Load | Cycles the pipeline waits |
|---|---|
| L1 hit | 0 |
| L1 miss, L2 hit | 6 |
| L1 miss, L2 miss | 12 |


# Testing the L2 cache

## Unit tests

I wrote `l2_cache_tb.cpp`, which tests the L2 on its own with a simple model of main memory. It can be run from `tb/` with `./doit.sh unit/l2_cache_tb.cpp`.

| Test | What it checks |
|---|---|
| Read miss and refill | An empty cache misses, then gives the right word |
| Read hit | Another word in the same block hits |
| Write-through | A store is sent to main memory |
| Store hit | The cached word is updated too |
| Write miss does not allocate | A store miss only goes to memory, so the next load still misses |
| Four-way associativity | Four blocks in the same set all stay cached |
| Pseudo-LRU eviction | A fifth block replaces the way chosen by the tree |
| Byte store | `sb` only changes one byte |
| Halfword store | `sh` only changes two bytes |

-   All L2 unit tests passed.
-   After connecting the L2, the existing unit tests and CPU tests also passed.

## Fixing the test script

If Verilator or `make` failed, `doit.sh` could carry on and run an old executable left in `obj_dir`, so a test could appear to pass without using the new code. I added `|| exit 1` after both commands, and `-Wno-fatal` so that warnings alone don't stop the build.


# Performance

We ran the reference `pdf` program with `gaussian.mem` and counted the cycles until `a0` reaches 15363.

| CPU version | Cycles |
|---|---|
| With both L1 caches | 161,643 |
| Final `main`, with the L2 added | 167,505 |

-   The final version took 5,862 more cycles (3.6% more).
-   These two rows are successive project versions, so they don't isolate the L2 on its own.
-   In our simulation, `data_mem` returns read data without extra wait states. An L2 hit therefore offers no refill-latency advantage over direct memory access, while an L2 miss adds 6 cycles.
-   With slower main memory we would expect the L2 to help, by answering some L1 misses itself, but we haven't measured this.
-   `pdf` still gave the right answer of 15363.

## Limitations

-   The L2 has no `ready` signal from main memory, so slower memory would need another handshake.
-   Accesses are assumed to be aligned and not to cross a block boundary.
-   The size and block size are parameters, but the replacement logic only works for 4 ways.