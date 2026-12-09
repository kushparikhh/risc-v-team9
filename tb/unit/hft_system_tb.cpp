/*
 *  Verifies the complete HFT system, exits with a 0 on success.
 *  CPU running trader.s + hft_io + trade_engine, all trading on the same price feed.
 *  program.hex must hold trader.s: run ./assemble.sh ../fpga/trader.s first.
 *  Uses the default TICK_PERIOD = 200, so a new price arrives every 200 cycles.
 */

#include "base_testbench.h"
#include <algorithm>
#include <cstdio>
#include <vector>

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

const int NUM_TICKS = 300;   // prices to trade on in each test

// What we observed during a run
struct RunStats
{
    int priceTicks = 0;      // new prices seen
    int mismatches = 0;      // ticks where hardware and software positions differed
    int countMismatches = 0; // ticks where the order counts differed
    int limitBreaches = 0;   // cycles where either position was outside +-5
    int pnlMismatches = 0;   // ticks where pnl differed from the testbench's own P&L calculation
    std::vector<unsigned int> swLatencies;
    std::vector<unsigned int> hwLatencies;
};

class HftSystemTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->rst = 0;
        top->mean_revert = 0;
        //output a0, latest_price, sw_position, hw_position, sw_latency, hw_latency,
        //       sw_order_count, hw_order_count, positions_match, pnl
    }

    void tick()
    {
        top->clk = 0;
        top->eval();
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
    }

    void reset()
    {
        top->eval();          // settle first, so the rising edge on rst is seen
        top->rst = 1;
        top->eval();
        top->rst = 0;
        top->eval();
    }

    // Run until NUM_TICKS new prices have arrived, checking the system every cycle.
    // A new price is the moment to compare: both traders have finished with the
    // previous price, and neither has reacted to the new one yet.
     RunStats run(int numTicks = NUM_TICKS)
    {
        RunStats stats;
        unsigned int lastPrice = top->latest_price;
        int refCash = 0;                      // the testbench's own cash: same rules as pnl_tracker
        int refPosition = 0;

        while (stats.priceTicks < numTicks)
        {
            tick();

            // Each position change is a trade at the current price
            int hwNow = (int)top->hw_position;
            if (hwNow != refPosition)
            {
                refCash -= (hwNow - refPosition) * (int)top->latest_price;
                refPosition = hwNow;
            }

            int sw = (int)top->sw_position;
            int hw = (int)top->hw_position;
            if (sw > 5 || sw < -5 || hw > 5 || hw < -5) stats.limitBreaches++;

            if (top->latest_price != lastPrice)   // new price this cycle
            {
                if ((int)top->pnl != refCash + refPosition * (int)lastPrice) stats.pnlMismatches++;
                lastPrice = top->latest_price;
                stats.priceTicks++;

                if (!top->positions_match) stats.mismatches++;
                if (top->sw_order_count != top->hw_order_count) stats.countMismatches++;
                if (top->sw_order_count > 0)
                {
                    stats.swLatencies.push_back(top->sw_latency);
                    stats.hwLatencies.push_back(top->hw_latency);
                }
            }
        }
        return stats;
    }
};

TEST_F(HftSystemTestbench, PositionsMatchEveryTickTest)
{
    // 1. Trade on 300 prices
    reset();
    RunStats stats = run();

    // 2. Check: hardware and software always agree, and the software (a0) mirrors its position
    EXPECT_EQ(stats.mismatches, 0);
    EXPECT_EQ((int)top->a0, (int)top->sw_position);
}

TEST_F(HftSystemTestbench, OrderCountsMatchTest)
{
    // 1. Trade on 300 prices
    reset();
    RunStats stats = run();

    // 2. Check: same number of orders, some sent and some blocked by the risk limit
    EXPECT_EQ(stats.countMismatches, 0);
    EXPECT_GT(top->hw_order_count, 0);
    EXPECT_LT(top->hw_order_count, (unsigned int)NUM_TICKS);
    printf("    %d prices, %u orders sent, %u blocked by the risk limit\n",
           NUM_TICKS, top->hw_order_count, NUM_TICKS - top->hw_order_count);
}

TEST_F(HftSystemTestbench, RiskLimitRespectedTest)
{
    // 1. Trade on 300 prices
    reset();
    RunStats stats = run();

    // 2. Check: neither position ever left +-5
    EXPECT_EQ(stats.limitBreaches, 0);
}

TEST_F(HftSystemTestbench, LatencyTest)
{
    // 1. Trade on 300 prices
    reset();
    RunStats stats = run();
    ASSERT_FALSE(stats.swLatencies.empty());

    // 2. Check: hardware always 1 cycle, software a handful of pipeline cycles
    std::sort(stats.swLatencies.begin(), stats.swLatencies.end());
    unsigned int swMin = stats.swLatencies.front();
    unsigned int swMax = stats.swLatencies.back();
    unsigned int swMedian = stats.swLatencies[stats.swLatencies.size() / 2];

    for (unsigned int hw : stats.hwLatencies) EXPECT_EQ(hw, 1);
    EXPECT_GE(swMin, 5);
    EXPECT_LE(swMax, 30);
    printf("    software latency: min %u, median %u, max %u cycles | hardware: 1 cycle\n",
           swMin, swMedian, swMax);
}

TEST_F(HftSystemTestbench, PnlMatchesReferenceTest)
{
    // 1. Trade on 300 prices, recomputing P&L in the testbench from every trade
    reset();
    RunStats stats = run();

    // 2. Check: the hardware P&L agrees on every tick
    EXPECT_EQ(stats.pnlMismatches, 0);
}

TEST_F(HftSystemTestbench, MeanRevertingMarketIsProfitableTest)
{
    // 1. Random-walk market: 1000 prices
    reset();
    RunStats walk = run(1000);
    int walkPnl = (int)top->pnl;

    // 2. Mean-reverting market: same strategy, 1000 prices
    top->mean_revert = 1;
    reset();
    RunStats revert = run(1000);
    int revertPnl = (int)top->pnl;

    // 3. Check: both traders still agree, P&L tracked correctly in both,
    //    and the strategy makes money when its assumption holds
    EXPECT_EQ(revert.mismatches, 0);
    EXPECT_EQ(walk.pnlMismatches, 0);
    EXPECT_EQ(revert.pnlMismatches, 0);
    EXPECT_GT(revertPnl, 0);
    EXPECT_GT(revertPnl, walkPnl);
    printf("    P&L after 1000 prices: random walk %d, mean-reverting %d\n", walkPnl, revertPnl);
}

int main(int argc, char **argv)
{
    top = new Vdut;
    tfp = new VerilatedVcdC;

    Verilated::traceEverOn(true);
    top->trace(tfp, 99);
    tfp->open("waveform.vcd");

    testing::InitGoogleTest(&argc, argv);
    auto res = RUN_ALL_TESTS();

    top->final();
    tfp->close();

    delete top;
    delete tfp;

    return res;
}