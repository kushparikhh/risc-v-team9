#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class ICacheTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->pc = 0xBFC00000;
        top->rst = 1;
        tick();
        top->rst = 0;
        memory();
    }

    // 1. Instruction memory returns the address as data
    void memory()
    {
        top->eval();
        top->memory_read_data = top->memory_address;
        top->eval();
    }

    // 2. One full clock cycle
    void tick()
    {
        top->clk = 0;
        memory();

        top->clk = 1;
        top->eval();
        top->clk = 0;
        memory();
    }

    // 3. Fetch instruction and return cycles waited
    int fetch(unsigned int pc)
    {
        top->pc = pc;
        memory();

        int cycles = 0;
        while (!top->ready && cycles < 20)
        {
            tick();
            cycles++;
        }
        tick();
        return cycles;
    }
};

// 1. Empty cache is not ready after reset
TEST_F(ICacheTestbench, ColdMissNotReadyTest)
{
    top->pc = 0xBFC00000;
    memory();

    // 2. Check
    EXPECT_EQ(top->ready, 0);
}

// 1. Fetch an instruction that is not in the cache
TEST_F(ICacheTestbench, MissTakesFiveCyclesTest)
{
    // 2. Check: miss takes 5 cycles
    EXPECT_EQ(fetch(0xBFC00014), 5);
    EXPECT_EQ(top->instr, 0xBFC00014);
}

// 1. Fetch the last instruction in a block
TEST_F(ICacheTestbench, RefillWholeBlockTest)
{
    top->pc = 0xBFC0003C;
    memory();
    tick();   // Miss detected

    // 2. Check: refill starts at the first word
    EXPECT_EQ(top->memory_address, 0xBFC00030);
    tick();
    EXPECT_EQ(top->memory_address, 0xBFC00034);
    tick();
    EXPECT_EQ(top->memory_address, 0xBFC00038);
    tick();
    EXPECT_EQ(top->memory_address, 0xBFC0003C);
    tick();

    // 3. Check: whole block is cached
    EXPECT_EQ(top->ready, 1);
    EXPECT_EQ(fetch(0xBFC00030), 0);
    EXPECT_EQ(top->instr, 0xBFC00030);
}

// 1. Fetch 8 consecutive instructions across 2 blocks
TEST_F(ICacheTestbench, StraightLineCodeTest)
{
    int waited = 0;
    for (unsigned int pc = 0xBFC00100; pc < 0xBFC00120; pc += 4)
    {
        waited += fetch(pc);
        EXPECT_EQ(top->instr, pc);
    }

    // 2. Check: only 2 misses, one for each block
    EXPECT_EQ(waited, 10);
}

// 1. Fetch two blocks that map to the same set
TEST_F(ICacheTestbench, TwoWaysTest)
{
    fetch(0xBFC00048);

    // 2. Check: second block causes a miss
    EXPECT_EQ(fetch(0xBFC00240), 5);

    // 3. Check: both blocks are cached
    EXPECT_EQ(fetch(0xBFC00048), 0);
    EXPECT_EQ(top->instr, 0xBFC00048);
    EXPECT_EQ(fetch(0xBFC00240), 0);
    EXPECT_EQ(top->instr, 0xBFC00240);
}

// 1. Fill both ways of set 4
TEST_F(ICacheTestbench, LruEvictionTest)
{
    fetch(0xBFC00048);   // A into way 0
    fetch(0xBFC00240);   // B into way 1
    fetch(0xBFC00048);   // A used last

    // 2. Check: C replaces B
    EXPECT_EQ(fetch(0xBFC0044C), 5);
    EXPECT_EQ(top->instr, 0xBFC0044C);

    // 3. Check: A is still cached
    EXPECT_EQ(fetch(0xBFC00048), 0);

    // 4. Check: B was evicted
    EXPECT_EQ(fetch(0xBFC00240), 5);
}

// 1. Fill the cache
TEST_F(ICacheTestbench, ResetEmptiesCacheTest)
{
    fetch(0xBFC00014);

    // 2. Assert reset
    top->rst = 1;
    tick();
    top->rst = 0;

    // 3. Check: cache is empty again
    EXPECT_EQ(fetch(0xBFC00014), 5);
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
