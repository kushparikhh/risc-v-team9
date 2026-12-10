/*
     Verifies the results of the data cache, exits with a 0 on success.
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class DataCacheTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->req = 0;
        top->write_enable = 0;
        top->address = 0;
        top->funct3 = 0b010;   // word
        top->write_data = 0;
        top->rst = 1;
        top->memory_ready = 1;  // Simulated memory responds immediately
        tick();
        top->rst = 0;
        memory();
    }

    // main memory model, every word holds its own address
    void memory()
    {
        top->eval();
        top->memory_read_data = top->memory_address;
        top->eval();
    }

    // one full clock cycle, memory answers before the rising edge
    void tick()
    {
        top->clk = 0;
        memory();
    
        top->clk = 1;
        top->eval();
        top->clk = 0;
        memory();
    }



    // load from an address and return how many cycles the cache was not ready
    int load(unsigned int address, unsigned int funct3)
    {
        top->req = 1;
        top->write_enable = 0;
        top->address = address;
        top->funct3 = funct3;
        memory();

        int cycles = 0;
        while (!top->ready && cycles < 20)
        {
            tick();
            cycles++;
        }
        tick();   // the cycle the load finishes, LRU is updated here
        return cycles;
    }

    // store to an address, a store never waits
    void store(unsigned int address, unsigned int data, unsigned int funct3)
    {
        top->req = 1;
        top->write_enable = 1;
        top->address = address;
        top->write_data = data;
        top->funct3 = funct3;
        memory();
        tick();

        top->req = 0;
        top->write_enable = 0;
        memory();
    }
};

// An empty cache is not ready for the first load
TEST_F(DataCacheTestbench, ColdMissNotReadyTest)
{
    top->req = 1;
    top->address = 0x10000;
    memory();

    EXPECT_EQ(top->ready, 0);
}

// A miss waits 6 cycles, then gives the correct word
TEST_F(DataCacheTestbench, MissTakesSixCyclesTest)
{
    EXPECT_EQ(load(0x10000, 0b010), 6);
    EXPECT_EQ(top->read_data, 0x10000);
}



// After a miss the whole block is cached, so every word in it hits
TEST_F(DataCacheTestbench, HitIsReadyTest)
{
    load(0x10000, 0b010);
    EXPECT_EQ(load(0x10000, 0b010), 0);
    EXPECT_EQ(load(0x1000C, 0b010), 0);   // last word of the block
    EXPECT_EQ(top->read_data, 0x1000C);
}

// lb copies the top bit of the byte into the upper 24 bits
TEST_F(DataCacheTestbench, LbSignExtendsTest)
{
    load(0x100F0, 0b000);   // word 0x000100F0, byte 0 is 0xF0
    EXPECT_EQ(top->read_data, 0xFFFFFFF0);
}

// lbu is unsigned, so the byte is padded with 0s
TEST_F(DataCacheTestbench, LbuZeroExtendsTest)
{
    load(0x100F0, 0b100);

    EXPECT_EQ(top->read_data, 0x000000F0);
}

// lh copies the top bit of the half word into the upper 16 bits
TEST_F(DataCacheTestbench, LhSignExtendsTest)
{
    load(0x18000, 0b001);   // word 0x00018000, half word 0 is 0x8000

    EXPECT_EQ(top->read_data, 0xFFFF8000);
}

// A store hit goes to memory straight away and also updates the cache
TEST_F(DataCacheTestbench, StoreHitWriteThroughTest)
{
    load(0x10000, 0b010);

    top->req = 1;
    top->write_enable = 1;
    top->address = 0x10000;
    top->write_data = 0xDEADBEEF;
    top->funct3 = 0b010;
    memory();

    EXPECT_EQ(top->ready, 1);
    EXPECT_EQ(top->memory_write_enable, 1);
    EXPECT_EQ(top->memory_address, 0x10000);
    EXPECT_EQ(top->memory_write_data, 0xDEADBEEF);

    tick();

    EXPECT_EQ(load(0x10000, 0b010), 0);
    EXPECT_EQ(top->read_data, 0xDEADBEEF);
}

// sb on a hit only changes one byte of the cached word
TEST_F(DataCacheTestbench, ByteStoreHitTest)
{
    load(0x10000, 0b010);   // word 0x00010000
    store(0x10001, 0xAB, 0b000);

    load(0x10000, 0b010);

    EXPECT_EQ(top->read_data, 0x0001AB00);
}

// A store miss only goes to memory, so the next load still misses
TEST_F(DataCacheTestbench, StoreMissNoAllocateTest)
{
    store(0x10800, 0x12345678, 0b010);

    EXPECT_EQ(load(0x10800, 0b010), 6);
}

// 0x10000 and 0x10800 share set 0, so they fill both ways together
TEST_F(DataCacheTestbench, TwoWaysTest)
{
    load(0x10000, 0b010);
    load(0x10800, 0b010);

    EXPECT_EQ(load(0x10000, 0b010), 0);
    EXPECT_EQ(top->read_data, 0x10000);
    EXPECT_EQ(load(0x10800, 0b010), 0);
    EXPECT_EQ(top->read_data, 0x10800);
}

// A third block in set 0 replaces the least recently used block
TEST_F(DataCacheTestbench, LruEvictionTest)
{
    load(0x10000, 0b010);   // A into way 0
    load(0x10800, 0b010);   // B into way 1
    load(0x10000, 0b010);   // A used last, so B is least recently used

    EXPECT_EQ(load(0x11000, 0b010), 6);   // C replaces B
    EXPECT_EQ(top->read_data, 0x11000);
    EXPECT_EQ(load(0x10000, 0b010), 0);   // A is still cached
    EXPECT_EQ(load(0x10800, 0b010), 6);   // B was evicted
}

// Reset clears every valid bit, so the cache is empty again
TEST_F(DataCacheTestbench, ResetEmptiesCacheTest)
{
    load(0x10000, 0b010);

    top->req = 0;
    top->rst = 1;
    tick();
    top->rst = 0;

    EXPECT_EQ(load(0x10000, 0b010), 6);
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