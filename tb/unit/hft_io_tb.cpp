/*
 *  Verifies the HFT memory-mapped peripheral block, exits with a 0 on success.
 *  Uses the default TICK_PERIOD = 10, so ticks arrive every 10 cycles.
 *  MMIO_addr is the 8-bit offset from base 0xFFFF0000 (top.sv decodes the upper bits).
 *  Registers: 0x00 TICK_SEQ, 0x04 PRICE, 0x08 ORDER (write), 0x0C POSITION, 0x10 SW_LATENCY
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class HftIoTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->rst = 0;
        top->mean_revert = 0;
        top->MMIO_addr = 0;
        top->MMIO_wdata = 0;
        top->MMIO_we = 0;
        //output MMIO_rdata, latest_price, tick, position, sw_latency, order_count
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

        unsigned int read(unsigned int offset)
    {
        top->MMIO_addr = 0xFFFF0000 + offset;
        top->eval();
        return top->MMIO_rdata;
    }

    void writeOrder(int side)
    {
        top->MMIO_addr = 0xFFFF0008;
        top->MMIO_wdata = (unsigned int)side;
        top->MMIO_we = 1;
        tick();               // order captured on this clock edge
        top->MMIO_we = 0;
        top->eval();
    }
    void waitForTick()
    {
        while (!top->tick) tick();
    }
};

TEST_F(HftIoTestbench, ReadPriceAndTickSeqTest)
{
    // 1. Reset: price 1000, no ticks yet
    reset();
    EXPECT_EQ(read(0x04), 1000);
    EXPECT_EQ(read(0x00), 0);

    // 2. After the first tick, TICK_SEQ is 1 and PRICE matches the feed
    waitForTick();
    EXPECT_EQ(read(0x00), 1);
    EXPECT_EQ(read(0x04), top->latest_price);
}

TEST_F(HftIoTestbench, OrdersUpdatePositionTest)
{
    // 1. Buy twice, sell once
    reset();
    writeOrder(1);
    writeOrder(1);
    writeOrder(-1);

    // 2. Check: position +1 (read through MMIO too), 3 orders
    EXPECT_EQ((int)top->position, 1);
    EXPECT_EQ((int)read(0x0C), 1);
    EXPECT_EQ(top->order_count, 3);

    // 3. Sell three times: position goes negative
    writeOrder(-1);
    writeOrder(-1);
    writeOrder(-1);
    EXPECT_EQ((int)read(0x0C), -2);
}

TEST_F(HftIoTestbench, LatencyMeasuredFromTickTest)
{
    // 1. Wait for a tick, then send an order 5 cycles later
    reset();
    waitForTick();            // tick visible now: latency counter = 0
    for (int i = 0; i < 5; i++) tick();
    writeOrder(1);

    // 2. Check: latency is 5 cycles
    EXPECT_EQ(read(0x10), 5);
}

TEST_F(HftIoTestbench, UnusedAddressReadsZeroTest)
{
    // 1. Read an address with no register behind it
    reset();

    // 2. Check
    EXPECT_EQ(read(0x20), 0);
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