/*
 *  Verifies the simulated price feed, exits with a 0 on success.
 *  Uses the default TICK_PERIOD = 10, so ticks arrive every 10 cycles.
 *  mean_revert = 0: random walk. 
 * mean_revert = 1: price pulled back toward 1000 on 1 tick in 4.
 */

#include "base_testbench.h"
#include <cstdio>

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class PriceFeedTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->rst = 0;
        top->mean_revert = 0;
        //output latest_price, tick_seq, tick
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
        top->eval();
        top->rst = 1;
        top->eval();
        top->rst = 0;
        top->eval();
    }
    
    // Fraction of price moves whose direction points toward 1000 (moves starting at exactly 1000 are skipped)
    double towardFraction(int numTicks)
    {
        int toward = 0, counted = 0;
        int prev = top->latest_price;
        for (int t = 0; t < numTicks; t++) {
            for (int i = 0; i < 10; i++) tick();
            int now = (int)top->latest_price;
            if (prev != 1000) {
                counted++;
                bool headingBack = (prev < 1000) ? (now > prev) : (now < prev);
                if (headingBack) toward++;
            }
            prev = now;
        }
        return (double)toward / counted;
    }
};

TEST_F(PriceFeedTestbench, ResetStateTest)
{
    // 1. Reset
    reset();

    // 2. Check: starting price, no ticks yet
    EXPECT_EQ(top->latest_price, 1000);
    EXPECT_EQ(top->tick_seq, 0);
    EXPECT_EQ(top->tick, 0);
}

TEST_F(PriceFeedTestbench, TickEveryPeriodTest)
{
    // 1. Reset, then run 9 cycles: no tick yet
    reset();
    for (int i = 0; i < 9; i++) tick();
    EXPECT_EQ(top->tick_seq, 0);

    // 2. 10th cycle: first tick
    tick();
    EXPECT_EQ(top->tick_seq, 1);
    EXPECT_EQ(top->tick, 1);

    // 3. Next cycle: pulse is only one cycle long
    tick();
    EXPECT_EQ(top->tick, 0);
}

TEST_F(PriceFeedTestbench, PriceStepsAreSmallTest)
{
    // 1. Watch 200 ticks: each move must be -2, -1, +1 or +2
    reset();
    int prev = top->latest_price;
    for (int t = 0; t < 200; t++) {
        for (int i = 0; i < 10; i++) tick();
        int now = (int)top->latest_price;
        int step = now - prev;
        EXPECT_TRUE(step == -2 || step == -1 || step == 1 || step == 2) << "step " << step;
        prev = now;
    }
}

TEST_F(PriceFeedTestbench, PriceStaysInRangeTest)
{
    // 1. Watch 5000 ticks: price must never leave [900, 1100]
    reset();
    int lo = 1000, hi = 1000;
    for (int t = 0; t < 5000; t++) {
        for (int i = 0; i < 10; i++) tick();
        int p = (int)top->latest_price;
        EXPECT_GE(p, 900);
        EXPECT_LE(p, 1100);
        if (p < lo) lo = p;
        if (p > hi) hi = p;
    }

    // 2. Check the price actually moves around (it's random, not stuck)
    EXPECT_GT(hi - lo, 10);
}

TEST_F(PriceFeedTestbench, RandomWalkHasNoPullTest)
{
    // 1. Random walk: watch 5000 ticks, count how often the price moves toward 1000
    reset();
    double toward = towardFraction(5000);

    printf("    moves toward 1000: %.1f%%\n", 100 * toward);

    // 2. Check: about half the moves head toward 1000, as you'd expect from a fair coin
    EXPECT_GT(toward, 0.45);
    EXPECT_LT(toward, 0.55);
}

TEST_F(PriceFeedTestbench, MeanReversionPullsBackTest)
{
    // 1. Mean-reverting market: same measurement
    reset();
    top->mean_revert = 1;
    double toward = towardFraction(5000);

    printf("    moves toward 1000: %.1f%%\n", 100 * toward);

    // 2. Check: clearly more moves head toward 1000 (expected about 62%: 25% forced + half of the rest)
    EXPECT_GT(toward, 0.57);
    EXPECT_LT(toward, 0.67);
}

TEST_F(PriceFeedTestbench, MeanReversionKeepsStepsSmallTest)
{
    // 1. Mean-reverting market: watch 2000 ticks
    reset();
    top->mean_revert = 1;
    int prev = top->latest_price;
    for (int t = 0; t < 2000; t++) {
        for (int i = 0; i < 10; i++) tick();
        int now = (int)top->latest_price;
        int step = now - prev;

        // 2. Check: flipping a step keeps its size, and the price stays in range
        EXPECT_TRUE(step == -2 || step == -1 || step == 1 || step == 2) << "step " << step;
        EXPECT_GE(now, 900);
        EXPECT_LE(now, 1100);
        prev = now;
    }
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