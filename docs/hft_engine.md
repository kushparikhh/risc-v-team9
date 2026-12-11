## HFT Engine
Branch: [`hft-engine`](https://github.com/kushparikhh/risc-v-team9/tree/hft-engine), built on top of the [`fpga`](https://github.com/kushparikhh/risc-v-team9/tree/fpga) branch (final commit [`89b2e80`](https://github.com/kushparikhh/risc-v-team9/commit/89b2e80)).

In order to take the pipelined RISC-V CPU on the FPGA further, I built a tick-to-trade system on top of it where a simulated exchange feeds prices to the CPU through a memory-mapped peripheral at `0xFFFF0000`. The same mean-reversion strategy runs both as RISC-V software (`trader.s`) and as a dedicated hardware trade engine (`trade_engine.sv`). Although both make identical trades on every tick, the hardware reacts in 1 cycle against 12 to 17 cycles (median 15) for the software. Additionally, a P&L tracker was added to show the effectiveness of the strategy on a random-walk market vs a mean-reverting market model. Results showed that it breaks even on the random walk and makes a steady profit when the market mean-reverts. The whole system runs on my Basys 3 board, with switches selecting what the display shows.


### Demo

<!-- HFT demo video  -->

### Background
Some definiitons of key financial terms can be found below:

- **Tick**: A new price arriving from the exchange.
- **Tick-to-trade latency**: The time from a tick arriving to an order being sent.
- **Position**: How much we hold. Buying adds 1 and selling takes 1 away, so a negative position means we have sold more than we bought (we are "short").
- **Mean reversion**: The bet that a price which has just fallen will come back up, and one that has just risen will come back down. Therefore the strategy buys after a fall and sells after a rise.
- **Risk limit**: Just like real trading systems we carry out a check before every order is sent. An order is skipped if it would take the position outside ±5.
- **P&L (profit and loss)**: Buying spends the price and selling earns it. `P&L = cash + (position * current price)`, so what we hold is valued at today's price.


### Design

The system is split into the blocks below, and `fpga/fpga_hft_top.sv` wraps them with everything the board needs (the same clock, reset and heartbeat as the F1 build):

#### Blocks

| Block | Purpose |
|---|---|
| `price_feed.sv` | The simulated exchange. Every `TICK_PERIOD` cycles it publishes a new price, moving by ±1 or ±2 (randomly picked by a 16-bit LFSR), kept between 900 and 1100 |
| `hft_io.sv` | The memory-mapped peripheral that lets the CPU read prices and send orders. It also measures the software's tick-to-trade latency |
| `trader.s` | The software trader, running on our pipelined CPU |
| `trade_engine.sv` | The hardware trader using the same strategy and risk limit, built as logic |
| `pnl_tracker.sv` | Tracks cash and P&L from the hardware engine's orders (value would match that of the software trader)|
| `hft_system.sv` | Connects the CPU, `hft_io` and `trade_engine` to one shared price feed. It has no board-specific logic, so it is what the system testbench tests |
| `fpga_hft_top.sv` | Adds the clock, reset, switches, LEDs and display around `hft_system` (same structure as the F1 build) |
| `bin2bcd.sv` | Converts binary values to decimal digits for the 7-segment display (extended design from Lab1) |

Both traders see exactly the same feed, so if they are working correctly their positions must always match. This is checked continuously using `positions_match` which is wired to an LED.

#### Board inputs and outputs

| Board input / output | Use |
|---|---|
| `btnC` | Reset |
| SW1, SW0 | Display: `00` software latency, `01` hardware latency, `10` price, `11` position |
| SW2 | Show P&L instead |
| SW3 | Market: random walk (down) or mean-reverting (up) |
| LD0 to LD4 | Position size as a bar |
| LD5 | Position is short |
| LD6 | Mean-reverting market selected |
| LD7 | Software and hardware positions match |
| LD15 | Heartbeat |

The feed ticks every 5,000,000 cycles (0.2 s at 25 MHz), slow enough to watch the price and position change. Both traders still react within nanoseconds of each tick.

`fpga/basys3_hft.xdc` maps each port to its pin on the board (taken from Digilent's Basys 3 master XDC), including the four switches, while the 100 MHz clock itself is defined by the Clocking Wizard IP's constraints.


### Memory-mapped I/O

Memory-mapped I/O gives a device its own range of addresses, so the CPU talks to it with ordinary `lw` and `sw` instructions. Any address starting with `0xFFFF` is decoded in the Memory stage of `top.sv`:

```sv
assign IsMMIOM = (ALUResultM[31:16] == 16'hFFFF);
assign ReadDataM = IsMMIOM ? MMIO_rdata : DataMemRDM; //Loads read the peripheral instead of data memory
```

Stores to this range go to the peripheral and never write data memory.

| Address | Register | Access | Purpose |
|---|---|---|---|
| `0xFFFF0000` | `TICK_SEQ` | Read | Tick count, changes when a new price arrives |
| `0xFFFF0004` | `PRICE` | Read | Latest price |
| `0xFFFF0008` | `ORDER` | Write | Send an order: +1 buy, -1 sell |
| `0xFFFF000C` | `POSITION` | Read | Current position (signed) |
| `0xFFFF0010` | `SW_LATENCY` | Read | Cycles from the last tick to the last software order |


### Software vs hardware trader

**`trader.s`** polls `TICK_SEQ` (reads it repeatedly in a loop) until it changes, reads the new price, compares it with the last one, checks the risk limit, then stores +1 or -1 to `ORDER`. We didn't implement interrupts into our CPU, so polling is the only way for it to notice a new price.

**`trade_engine.sv`** does the same thing in hardware. The comparison, the new position and the risk check are all combinational, so the decision is ready in the same cycle as the tick, and the order is registered so it leaves 1 cycle later.

The difference comes from how the work is done. In software, each step is an instruction going through the pipeline one after another, plus the time spent waiting in the polling loop, and every taken branch costs 2 cycles. In hardware, all the steps happen at once.

| Trader | Tick-to-trade latency | At 25 MHz |
|---|---|---|
| Software (`trader.s` on our CPU) | 12 to 17 cycles (median 15) | about 600 ns |
| Hardware (`trade_engine.sv`) | 1 cycle | 40 ns |

The software latency also varies (12 to 17 cycles) depending on where the CPU is in its polling loop when a tick arrives and on whether it buys or sells, while the hardware latency is always exactly 1 cycle.


### Market models

`price_feed.sv` has two modes, selected by a switch on the board:

- **Random walk** (`mean_revert = 0`): each step is equally likely to go up or down, so the past says nothing about the next move, meaning that no strategy should have an edge.
- **Mean-reverting** (`mean_revert = 1`): on 1 tick in 4, a step that points away from 1000 is flipped to point back towards it, so after simulation we found that about 62% of moves head back towards 1000. Here the strategy's assumption holds.

```sv
//Mean reversion: if the step points away from START_PRICE, flip it
if (revert_now && ((latest_price < START_PRICE) != (step > 0)))
    step = -step;
```

### Testing

| Testbench | Tests | Checks |
|---|---|---|
| `price_feed_tb` | 7 | Reset, tick timing, step size, price range, about 50% of moves towards 1000 on the random walk and about 63% when mean-reverting |
| `hft_io_tb` | 4 | Reading price and tick count, orders updating the position, latency measured from the tick, unused addresses reading 0 |
| `trade_engine_tb` | 7 | Buy on a fall, sell on a rise, one cycle order pulse, both risk limits, 1 cycle latency |
| `pnl_tracker_tb` | 7 | Cash on buys and sells, profit and loss when the price moves, a full buy and sell round trip |
| `bin2bcd_tb` | 7 | Edge cases plus all 10,000 inputs from 0 to 9999 |
| `hft_system_tb` | 6 | CPU running `trader.s` + hardware engine together (see below) |

`hft_system_tb` runs the whole system for 300 to 1,000 prices and checks that:

- The software and hardware positions and order counts match on every tick.
- Neither position ever leaves ±5.
- The hardware latency is always 1 cycle, and the software latency is 12 to 17 cycles.
- The hardware P&L matches the testbench's own P&L calculation on every tick.
- The strategy makes more money in the mean-reverting market than on the random walk.

It needs `trader.s` in `program.hex`, so it is run separately from `run_all.sh`:

```bash
./assemble.sh ../fpga/trader.s
./doit.sh unit/hft_system_tb.cpp
```

### Results

| | |
|---|---|
| Software latency | 12 to 17 cycles (median 15) |
| Hardware latency | 1 cycle |
| P&L after 1,000 prices (simulation) | +32 on the random walk, +358 mean-reverting |
| Clock | 25 MHz (40 ns period) |
| Worst negative slack (setup) | <!-- fill in --> |
| Worst hold slack | <!-- fill in --> |
| LUTs | <!-- fill in --> |
| Flip-flops | <!-- fill in --> |

The software latency also varies (12 to 17 cycles) depending on where the CPU is in its polling loop when a tick arrives and on whether it buys or sells, while the hardware latency is always exactly 1 cycle.

On the board, the P&L moves above and below 0 on the random walk, and rises steadily in the mean-reverting market. LD7 stays lit throughout, showing the two traders agree.

**Timing summary (Vivado):** Every setup, hold and pulse width check is met, with no failing endpoints.

<img width="944" height="211" alt="Timing Summary hft-engine" src="https://github.com/user-attachments/assets/80a64793-8e9b-40b7-8724-8c04e0c0798c" />

**Utilisation (Vivado):** The whole HFT system, including both traders and the P&L tracker, still uses only about a fifth of the FPGA's logic.

<img width="566" height="268" alt="Utilisation report hft_engine" src="https://github.com/user-attachments/assets/0ceba081-12ef-4dd3-9ef9-b1051546d665" />


### Issues encountered

- **System test failing with no software trades**: Initially the hardware engine traded but the software never did since `run_all.sh` had restored the test program into `program.hex`, so the CPU was not running `trader.s`. Now the test explicitly states that `trader.s` must be assembled first and is run on its own.
- **Measuring mean reversion**: My first test counted a move as "towards 1000" only if the distance to 1000 got smaller, and only measured 54%. Near 1000, a move like 999 to 1001 heads the right way without reducing the distance. Counting by direction instead gave 63%, close to the expected 62.5%.
- - **Clock defined twice**: Vivado gave critical warnings because the 100 MHz clock was defined both by the Clocking Wizard IP and by my XDC. First removing `-add` reduced it to an "overrides" warning, and removing my `create_clock` line entirely left a single clock definition with no warnings. ([`89b2e80`](https://github.com/kushparikhh/risc-v-team9/commit/89b2e80)).
