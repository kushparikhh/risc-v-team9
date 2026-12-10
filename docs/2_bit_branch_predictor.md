# 6. Branch Predictor (2-bit + BTB)
Branch: [`branch-predictor`](https://github.com/kushparikhh/risc-v-team9/tree/branch-predictor) (final commit [`404c15d`](https://github.com/kushparikhh/risc-v-team9/commit/404c15d)), merged into `main` with the pipeline.

I designed, tested and integrated the branch predictor. It is a 16 entry branch target buffer (BTB) with a 2-bit saturating counter per entry. It predicts in Fetch and is corrected in Execute. On the reference `pdf` program it reduces the cycle count by 16.9% (a 1.20x speed-up).

### Why the pipeline needs a predictor:
In our pipeline a branch is only resolved in Execute, two stages after it is fetched. Without a predictor, Fetch always continues with `PC + 4`. Every taken branch is therefore discovered two cycles late, and the two instructions behind it in Fetch and Decode are flushed by the hazard unit (`FlushD` and `FlushE`). Each wrong path costs 2 cycles.

A predictor removes this penalty whenever it guesses correctly. Two things are needed in Fetch, before the instruction has even been decoded:

- a **direction**: will this branch be taken? This is given by the counter.
- a **target**: if it is taken, where does it go? The target (`PC + imm`) is normally only calculated in Execute, so it is stored in the BTB the first time the branch is resolved.

### 1-bit vs 2-bit predictors:
The simplest predictor stores one bit per branch: the outcome of the last time it executed. A 2-bit predictor stores a saturating counter, so a branch must go the unexpected way **twice in a row** before the prediction changes.

**1-bit predictor:** the prediction is whatever happened last time.

```mermaid
stateDiagram-v2
    direction LR
    NT: 0 Predict not taken
    T: 1 Predict taken
    NT --> NT: not taken
    NT --> T: taken
    T --> T: taken
    T --> NT: not taken
```

**2-bit saturating counter:** states `00` and `01` predict not taken, `10` and `11` predict taken. A taken branch increments the counter and a not taken branch decrements it, saturating at `00` and `11`. The prediction is simply bit 1 of the counter.

```mermaid
stateDiagram-v2
    direction LR
    SN: 00 Strongly not taken
    WN: 01 Weakly not taken
    WT: 10 Weakly taken
    ST: 11 Strongly taken
    SN --> SN: not taken
    SN --> WN: taken
    WN --> SN: not taken
    WN --> WT: taken
    WT --> WN: not taken
    WT --> ST: taken
    ST --> WT: not taken
    ST --> ST: taken
```

| State | Prediction | If taken | If not taken |
|---|---|---|---|
| `00` strongly not taken | Not taken | `01` | `00` |
| `01` weakly not taken | Not taken | `10` | `00` |
| `10` weakly taken | Taken | `11` | `01` |
| `11` strongly taken | Taken | `11` | `10` |

The extra state is a form of hysteresis. A single unusual outcome only moves a strong state to the weak state on the same side, so the prediction does not change.

### What causes mispredictions

**1. Loop exits and re-entries.** Consider a loop whose `bne` is taken N-1 times and then falls through once, and which is itself run many times (for example an inner loop).

- With a **1-bit** predictor, the exit is mispredicted (predicted taken, actually not taken). The bit is now 0, so when the loop is entered again, the first `bne` is also mispredicted (predicted not taken, actually taken). That is **two mispredictions per loop**.
- With a **2-bit** predictor, the counter is at `11` before the exit. The exit is still mispredicted, but it only moves the counter to `10`, which still predicts taken. When the loop is entered again the first `bne` is predicted correctly. That is **one misprediction per loop**.

For a loop of 10 iterations run 100 times, this is about 200 mispredictions with 1 bit and 100 with 2 bits, saving roughly 200 cycles at 2 cycles each.

**2. Alternating branches.** A branch that goes T, N, T, N, ... defeats both predictors. A 1-bit predictor always predicts the previous outcome, so it is wrong every time. A 2-bit counter that starts in a weak state also oscillates between `01` and `10` and is wrong every time, while one that starts in a strong state is wrong half the time. Patterns like this need a predictor with branch history (such as a correlating or perceptron predictor), which we decided not to implement.

**3. Cold BTB misses.** The first time a branch is fetched it has no valid BTB entry, so it is predicted not taken. If it is taken, this costs 2 cycles. After reset every counter is `01` (weakly not taken), so a single taken outcome moves it to `10` and the branch is predicted taken from its second execution onwards.

**4. Aliasing in the BTB index.** The BTB has 16 entries indexed by `PC[5:2]`, so any two branches whose addresses differ by a multiple of 64 bytes map to the same entry. The remaining bits `PC[31:6]` are stored as a tag. A hit requires the entry to be valid and the tag to match, so one branch is never redirected to another branch's target. However, the two branches still compete for the entry: each update overwrites the tag, so the other branch then misses and is predicted not taken. The counter is also not reset when the tag changes, so a newly installed branch inherits the previous branch's counter. In our test programs the branches are close together, so aliasing is rare, but in a larger program a bigger table would be needed.

**5. Jumps.** Only conditional branches update the predictor (`update_en` comes from `BranchE`). `jal` and `jalr` are not predicted, so they always redirect from Execute and cost 2 cycles.

### Design

`rtl/branch_predictor.sv` contains four arrays of 16 entries each: `valid`, `tag` (26 bits), `target` (32 bits) and `counter` (2 bits).

| Port | Stage | Purpose |
|---|---|---|
| `pc_f` | Fetch | PC of the instruction being fetched |
| `predict_taken` | Fetch | `valid && tag match && counter[1]` |
| `predict_target` | Fetch | Stored target for that entry |
| `update_en` | Execute | High when the instruction in Execute is a branch |
| `pc_e` | Execute | PC of the branch being resolved |
| `taken_e` | Execute | Actual outcome of the branch |
| `target_e` | Execute | Actual target (`PC + imm`) |

**Predict (Fetch).** The lookup is combinational. `PCF` is split into the index `PCF[5:2]` and the tag `PCF[31:6]`, and the prediction is available in the same cycle that the instruction is fetched. Bits `[1:0]` are not used, since instructions are word aligned.

**Update (Execute).** On the rising edge, if `update_en` is high, the entry at `PCE[5:2]` is marked valid, the tag and target are written, and the counter is incremented or decremented with saturation. On reset all entries are invalid and all counters are `01`.

### Wiring into the pipeline

The prediction has to travel with its instruction so that Execute can check whether the guess was correct. I added a `PredTaken` bit to the IF/ID and ID/EX pipeline registers:

- `PredictTakenF` from the predictor is stored in `if_id_reg` as `PredTakenD`.
- `PredTakenD` is stored in `id_ex_reg` as `PredTakenE`.
- Both registers clear the bit on reset and on a flush, so a flushed instruction never carries a stale prediction.

**Next PC (`pc_top.sv`).** The next PC multiplexer was extended from 3 to 4 inputs:

```sv
case (PCSrcE)
    2'b00: PCNextF = PredictTakenF ? PredictTargetF : PCPlus4F; //follow the predictor
    2'b01: PCNextF = PCTargetE;
    2'b10: PCNextF = ALUResultE & ~32'd1; //jalr
    2'b11: PCNextF = PCPlus4E; //predicted taken but not taken
endcase
```

When Execute has nothing to correct (`00`), Fetch follows the predictor. The new `11` input is needed because a branch that was wrongly predicted taken has to return to the instruction after itself, which is `PCPlus4E`, not the current `PCPlus4F`.

**Correction (`top.sv`).** `PCSrcE` is only non-zero when Execute must override Fetch:

| Condition | `PCSrcE` | Next PC |
|---|---|---|
| `jalr` | `10` | `(rs1 + imm) & ~1` |
| `jal` | `01` | `PCTargetE` |
| Branch taken, predicted not taken | `01` | `PCTargetE` |
| Branch not taken, predicted taken | `11` | `PCPlus4E` |
| Prediction correct, or not a branch | `00` | Predictor |

The hazard unit already flushes Decode and Execute whenever `PCSrcE != 00`, so no changes to it were needed. A correct prediction costs 0 cycles and a misprediction costs 2, the same as an unpredicted taken branch.

**Update connections:** `update_en = BranchE`, `pc_e = PCE`, `taken_e = BranchTakenE`, `target_e = PCTargetE`. When the data cache was integrated, Junhao changed `update_en` to `BranchE & ~StallE` ([`0cb5473`](https://github.com/kushparikhh/risc-v-team9/commit/0cb5473)), so that a branch held in Execute during a cache stall only updates its counter once.

### Testing

`tb/unit/branch_predictor_tb.cpp` ([`31dda78`](https://github.com/kushparikhh/risc-v-team9/commit/31dda78)) tests the module on its own. All 6 tests pass:

| Test | Checks |
|---|---|
| `ResetPredictsNotTakenTest` | After reset, an unseen PC is predicted not taken |
| `LearnsTakenTest` | One taken outcome moves `01` to `10`, and the correct target is predicted |
| `SaturatesTest` | Five taken outcomes saturate at `11`, and one not taken only reaches `10` (still taken) |
| `SwitchesAfterTwoMissesTest` | From `11`, two not taken outcomes are needed to predict not taken |
| `TagMismatchTest` | `0x54` shares an index with `0x14` but has a different tag, so it is not predicted taken |
| `NoUpdateWhenDisabledTest` | Nothing is learned while `update_en` is low |

At CPU level, all of the existing CPU tests passed with the predictor wired in. Tests 6 (all branches, taken and not taken) and 11 (flushing after a taken branch or jump) are the most relevant, since a wrong correction path would change `a0`.

### Results

**First iteration (cold miss):** the branch at `0xBFC00098` is not in the BTB yet, so it is resolved in Execute (`PCSrcE = 01`) and 2 instructions are flushed.

<img width="2400" height="334" alt="Screenshot 2026-12-10 153954" src="https://github.com/user-attachments/assets/d1ae40db-8689-4400-9c3a-047f9cf8fd58" />


**Second iteration (correct prediction):** `PredictTakenF` goes high when the branch is fetched, Fetch jumps straight back to `0xBFC0007C`, and `PCSrcE` stays `00`, so no cycles are lost.

<img width="2374" height="306" alt="Screenshot 2026-12-10 154016" src="https://github.com/user-attachments/assets/b9f7fc8c-ac80-45d3-b847-62770a1feab2" />


I added `TestPdfCycles` to `tb/tests/verify.cpp` ([`404c15d`](https://github.com/kushparikhh/risc-v-team9/commit/404c15d)). It runs the reference `pdf` program with `gaussian.mem`, counts the cycles until `a0` reaches its final value of 15363, and prints the count. For the baseline I tied `update_en` to 0, so the predictor never learns and Fetch always uses `PC + 4`.

| Configuration | `pdf` cycles (gaussian) |
|---|---|
| Final CPU, no predictor (always `PC + 4`) | 199,235 |
| Final CPU, 2-bit predictor + BTB | 167,505 |
| Saving | 31,730 cycles (15.9% fewer, 1.19x speed-up) |

<img width="986" height="194" alt="Screenshot 2026-12-10 151552" src="https://github.com/user-attachments/assets/f76396a0-e0f5-47d7-8435-69e4189b5c34" />

<img width="972" height="196" alt="Screenshot 2026-12-10 151926" src="https://github.com/user-attachments/assets/c6cb41fa-3796-4662-ab3e-480faeaac82f" />

Almost all of the branches in `pdf` are the `BNE` at the bottom of a loop, which is the case where a 2-bit counter performs best.

### Issues encountered

- **Prediction outputs not driven** ([`1d925b3`](https://github.com/kushparikhh/risc-v-team9/commit/1d925b3) to [`31dda78`](https://github.com/kushparikhh/risc-v-team9/commit/31dda78)): my first version of the module contained only the update logic, so `predict_taken` and `predict_target` had no driver. I added the combinational hit check and lookup, and wrote the unit tests at the same time to confirm the counter behaviour.
- **Returning from a wrong "taken" prediction**: the original 3 input multiplexer had no way to go back to the instruction after a branch that was predicted taken but not taken, because `PCPlus4F` by then belongs to the predicted path. I added the `PCPlus4E` input and the `11` case of `PCSrcE` ([`e627ece`](https://github.com/kushparikhh/risc-v-team9/commit/e627ece)).
- **Restoring `update_en` after measuring**: the baseline measurement required `update_en` to be tied to 0. It had to be restored to `BranchE` before committing, otherwise the predictor would have been silently disabled while every test still passed, since the predictor only affects timing and not results.
- **Verilator lint warnings** ([`f603870`](https://github.com/kushparikhh/risc-v-team9/commit/f603870)): with `-Wall` enabled, Verilator reported that bits `[1:0]` of `pc_f` and `pc_e` are never used (instructions are word aligned), and a missing newline at the end of the file. I wrapped the ports in `lint_off UNUSED`, used the `ENTRIES` parameter for the array sizes instead of a hard coded 16, made the reset asynchronous to match the pipeline registers, and added the newline. The branch predictor tests (6/6) and all CPU tests still passed afterwards.