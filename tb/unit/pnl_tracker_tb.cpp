/*
 *  Verifies the P&L tracker, exits with a 0 on success.
 *  The testbench acts as the trade engine and market feed: it sends orders and moves the price.
 *  cash: buy pays the price, sell receives it.  P&L = cash + position * price.
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class PnlTrackerTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->rst = 0;
        top->order_valid = 0;
        top->order_side = 0;
        top->position = 0;
        top->latest_price = 1000;
        //output cash, pnl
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

    // Send one order at a price, like the trade engine does (position is after the order)
    void order(int side, int positionAfter, unsigned int price)
    {
        top->latest_price = price;
        top->order_side = side;
        top->position = positionAfter;
        top->order_valid = 1;
        tick();               // cash updated on this edge
        top->order_valid = 0;
        tick();               // pnl registered on this edge
    }

    // Move the price with no trade
    void setPrice(unsigned int price)
    {
        top->latest_price = price;
        tick();               // pnl registered on this edge
    }
};

TEST_F(PnlTrackerTestbench, ResetStateTest)
{
    // 1. Reset
    reset();

    // 2. Check: no cash, no P&L
    EXPECT_EQ((int)top->cash, 0);
    EXPECT_EQ((int)top->pnl, 0);
}

TEST_F(PnlTrackerTestbench, BuyPaysPriceTest)
{
    // 1. Buy 1 at 998
    reset();
    order(1, 1, 998);

    // 2. Check: cash paid out, but P&L is 0 (we hold something worth exactly what we paid)
    EXPECT_EQ((int)top->cash, -998);
    EXPECT_EQ((int)top->pnl, 0);
}

TEST_F(PnlTrackerTestbench, SellReceivesPriceTest)
{
    // 1. Sell 1 at 1003 (go short)
    reset();
    order(-1, -1, 1003);

    // 2. Check
    EXPECT_EQ((int)top->cash, 1003);
    EXPECT_EQ((int)top->pnl, 0);
}

TEST_F(PnlTrackerTestbench, PriceRiseAfterBuyTest)
{
    // 1. Buy at 998, price rises to 1001
    reset();
    order(1, 1, 998);
    setPrice(1001);

    // 2. Check: worked example from the module header, +3 profit
    EXPECT_EQ((int)top->pnl, 3);
}

TEST_F(PnlTrackerTestbench, PriceRiseWhenShortTest)
{
    // 1. Sell at 1000, price rises to 1004
    reset();
    order(-1, -1, 1000);
    setPrice(1004);

    // 2. Check: short position loses when the price rises
    EXPECT_EQ((int)top->pnl, -4);
}

TEST_F(PnlTrackerTestbench, RoundTripTest)
{
    // 1. Buy twice at 995, then sell both at 1000
    reset();
    order(1, 1, 995);
    order(1, 2, 995);
    order(-1, 1, 1000);
    order(-1, 0, 1000);

    // 2. Check: flat again, profit locked in as cash (2 x 5)
    EXPECT_EQ((int)top->cash, 10);
    EXPECT_EQ((int)top->pnl, 10);

    // 3. Price moves: no position, so P&L stays the same
    setPrice(1050);
    EXPECT_EQ((int)top->pnl, 10);
}

TEST_F(PnlTrackerTestbench, NoOrderNoCashChangeTest)
{
    // 1. Price moves with no orders
    reset();
    setPrice(1010);
    setPrice(990);

    // 2. Check: nothing traded, nothing gained
    EXPECT_EQ((int)top->cash, 0);
    EXPECT_EQ((int)top->pnl, 0);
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