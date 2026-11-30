/*
 *  Verifies the results of the instruction memory, exits with a 0 on success.
 *  program.hex holds bytes EF BE AD DE 78 56 34 12.
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class ImemTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->pc = 0xBFC00000;
        //output instr
    }
};

TEST_F(ImemTestbench, FirstInstructionTest)
{
    // 1. Point the PC at the first instruction
    top->pc = 0xBFC00000;
    top->eval();

    // 2. Check: the 4 bytes are joined little-endian (lowest byte last)
    EXPECT_EQ(top->instr, 0xDEADBEEF);
}

TEST_F(ImemTestbench, SecondInstructionTest)
{
    // 1. Move the PC on by 4
    top->pc = 0xBFC00004;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->instr, 0x12345678);
}

TEST_F(ImemTestbench, TopOfMemoryTest)
{
    // 1. Point the PC at the last instruction in the 4 KiB memory
    top->pc = 0xBFC00FFC;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->instr, 0x11223344);
}

TEST_F(ImemTestbench, PcChangeTest)
{
    // 1. Read the second instruction
    top->pc = 0xBFC00004;
    top->eval();
    EXPECT_EQ(top->instr, 0x12345678);

    // 2. Go back to the first instruction
    top->pc = 0xBFC00000;
    top->eval();

    // 3. Check the output followed the PC
    EXPECT_EQ(top->instr, 0xDEADBEEF);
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