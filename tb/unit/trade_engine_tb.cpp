/*
 *  Verifies the hardware trade engine, exits with a 0 on success.
 *  The testbench drives tick and latest_price directly, acting as the market feed.
 *  Strategy: price fell -> buy (+1), price rose -> sell (-1), position limited to +-5.
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class TradeEngineTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->rst = 0;
        top->tick = 0;
        top->latest_price = 1000;
        //output order_valid, order_side, hw_position, hw_latency, hw_order_count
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

    // Publish a new price for one cycle, like price_feed does
    void newPrice(unsigned int price)
    {
        top->latest_price = price;
        top->tick = 1;
        tick();
        top->tick = 0;
        top->eval();
    }

    // Publish a price, then let a few quiet cycles pass
    void newPriceAndWait(unsigned int price)
    {
        newPrice(price);
        for (int i = 0; i < 3; i++) tick();
    }
};

TEST_F(TradeEngineTestbench, ResetStateTest)
{
    // 1. Reset
    reset();

    // 2. Check: no orders, flat position
    EXPECT_EQ(top->order_valid, 0);
    EXPECT_EQ((int)top->hw_position, 0);
    EXPECT_EQ(top->hw_order_count, 0);
}

TEST_F(TradeEngineTestbench, PriceFallBuysTest)
{
    // 1. Price falls from the 1000 start price
    reset();
    newPrice(998);

    // 2. Check: buy order sent the cycle after the tick
    EXPECT_EQ(top->order_valid, 1);
    EXPECT_EQ((int)top->order_side, 1);
    EXPECT_EQ((int)top->hw_position, 1);
}

TEST_F(TradeEngineTestbench, PriceRiseSellsTest)
{
    // 1. Price rises from the 1000 start price
    reset();
    newPrice(1001);

    // 2. Check: sell order
    EXPECT_EQ(top->order_valid, 1);
    EXPECT_EQ((int)top->order_side, -1);
    EXPECT_EQ((int)top->hw_position, -1);
}

TEST_F(TradeEngineTestbench, OrderIsOneCyclePulseTest)
{
    // 1. One price change, then quiet cycles
    reset();
    newPrice(999);
    EXPECT_EQ(top->order_valid, 1);
    tick();

    // 2. Check: order_valid drops after one cycle, only one order
    EXPECT_EQ(top->order_valid, 0);
    EXPECT_EQ(top->hw_order_count, 1);
}

TEST_F(TradeEngineTestbench, PositionLimitTest)
{
    // 1. Price falls 8 times in a row: wants to buy 8 times
    reset();
    unsigned int price = 1000;
    for (int i = 0; i < 8; i++)
    {
        price -= 1;
        newPriceAndWait(price);
    }

    // 2. Check: stopped at +5, only 5 orders sent
    EXPECT_EQ((int)top->hw_position, 5);
    EXPECT_EQ(top->hw_order_count, 5);

    // 3. Price rises: sells are still allowed
    newPriceAndWait(price + 2);
    EXPECT_EQ((int)top->hw_position, 4);
}

TEST_F(TradeEngineTestbench, NegativeLimitTest)
{
    // 1. Price rises 7 times in a row: wants to sell 7 times
    reset();
    unsigned int price = 1000;
    for (int i = 0; i < 7; i++)
    {
        price += 2;
        newPriceAndWait(price);
    }

    // 2. Check: stopped at -5
    EXPECT_EQ((int)top->hw_position, -5);
    EXPECT_EQ(top->hw_order_count, 5);
}

TEST_F(TradeEngineTestbench, LatencyIsOneCycleTest)
{
    // 1. Two price changes with quiet cycles between them
    reset();
    newPriceAndWait(999);
    newPriceAndWait(1001);

    // 2. Check: every order leaves 1 cycle after its tick
    EXPECT_EQ(top->hw_latency, 1);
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