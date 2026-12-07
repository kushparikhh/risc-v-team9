/*
 *  Verifies the results of the hazard unit, exits with a 0 on success.
 *  ForwardAE/ForwardBE: 00 = register file, 01 = Writeback, 10 = Memory
 *  Load-use: StallF = StallD = FlushE = 1
 *  Taken branch/jump (PCSrcE != 00): FlushD = FlushE = 1
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class HazardUnitTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->Rs1E = 0;
        top->Rs2E = 0;
        top->RdM = 0;
        top->RdW = 0;
        top->RegWriteM = 0;
        top->RegWriteW = 0;
        top->Rs1D = 0;
        top->Rs2D = 0;
        top->RdE = 0;
        top->ResultSrcE = 0;
        top->PCSrcE = 0;
        //output ForwardAE, ForwardBE, StallF, StallD, FlushD, FlushE
    }
};

TEST_F(HazardUnitTestbench, NoHazardTest)
{
    // 1. Different registers everywhere
    top->Rs1E = 1;
    top->Rs2E = 2;
    top->RdM = 3;
    top->RdW = 4;
    top->RegWriteM = 1;
    top->RegWriteW = 1;
    top->eval();

    // 2. Check: nothing forwarded, stalled or flushed
    EXPECT_EQ(top->ForwardAE, 0b00);
    EXPECT_EQ(top->ForwardBE, 0b00);
    EXPECT_EQ(top->StallF, 0);
    EXPECT_EQ(top->StallD, 0);
    EXPECT_EQ(top->FlushD, 0);
    EXPECT_EQ(top->FlushE, 0);
}

TEST_F(HazardUnitTestbench, ForwardFromMemoryTest)
{
    // 1. rs1 and rs2 in Execute both match rd in Memory
    top->Rs1E = 5;
    top->Rs2E = 5;
    top->RdM = 5;
    top->RegWriteM = 1;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->ForwardAE, 0b10);
    EXPECT_EQ(top->ForwardBE, 0b10);
}

TEST_F(HazardUnitTestbench, ForwardFromWritebackTest)
{
    // 1. rs1 matches rd in Writeback, rs2 does not
    top->Rs1E = 6;
    top->Rs2E = 7;
    top->RdW = 6;
    top->RegWriteW = 1;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->ForwardAE, 0b01);
    EXPECT_EQ(top->ForwardBE, 0b00);
}

TEST_F(HazardUnitTestbench, MemoryBeatsWritebackTest)
{
    // 1. Same register written by both Memory and Writeback stages
    top->Rs1E = 8;
    top->RdM = 8;
    top->RdW = 8;
    top->RegWriteM = 1;
    top->RegWriteW = 1;
    top->eval();

    // 2. Check: newest value (Memory) wins
    EXPECT_EQ(top->ForwardAE, 0b10);
}

TEST_F(HazardUnitTestbench, NoForwardWithoutRegWriteTest)
{
    // 1. Registers match, but the later instructions don't write (e.g. stores/branches)
    top->Rs1E = 9;
    top->RdM = 9;
    top->RdW = 9;
    top->RegWriteM = 0;
    top->RegWriteW = 0;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->ForwardAE, 0b00);
}

TEST_F(HazardUnitTestbench, NeverForwardX0Test)
{
    // 1. x0 "written" in Memory and read in Execute
    top->Rs1E = 0;
    top->RdM = 0;
    top->RegWriteM = 1;
    top->eval();

    // 2. Check: x0 is always 0, never forwarded
    EXPECT_EQ(top->ForwardAE, 0b00);
}

TEST_F(HazardUnitTestbench, LoadUseStallTest)
{
    // 1. lw x10 in Execute, instruction in Decode reads x10
    top->ResultSrcE = 0b01;
    top->RdE = 10;
    top->Rs1D = 10;
    top->eval();

    // 2. Check: hold Fetch and Decode, NOP into Execute
    EXPECT_EQ(top->StallF, 1);
    EXPECT_EQ(top->StallD, 1);
    EXPECT_EQ(top->FlushE, 1);
    EXPECT_EQ(top->FlushD, 0);

    // 3. Same but the dependency is on rs2
    top->Rs1D = 0;
    top->Rs2D = 10;
    top->eval();

    // 4. Check
    EXPECT_EQ(top->StallF, 1);
}

TEST_F(HazardUnitTestbench, NoStallForNonLoadTest)
{
    // 1. ALU instruction (not a load) in Execute writes the register Decode needs
    top->ResultSrcE = 0b00;
    top->RdE = 10;
    top->Rs1D = 10;
    top->eval();

    // 2. Check: forwarding handles this, no stall
    EXPECT_EQ(top->StallF, 0);
    EXPECT_EQ(top->StallD, 0);
    EXPECT_EQ(top->FlushE, 0);
}

TEST_F(HazardUnitTestbench, NoStallForLoadToX0Test)
{
    // 1. Load into x0 in Execute, Decode reads x0
    top->ResultSrcE = 0b01;
    top->RdE = 0;
    top->Rs1D = 0;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->StallF, 0);
}

TEST_F(HazardUnitTestbench, BranchFlushTest)
{
    // 1. Taken branch / jal resolved in Execute
    top->PCSrcE = 0b01;
    top->eval();

    // 2. Check: the 2 wrongly fetched instructions are flushed, no stall
    EXPECT_EQ(top->FlushD, 1);
    EXPECT_EQ(top->FlushE, 1);
    EXPECT_EQ(top->StallF, 0);

    // 3. jalr
    top->PCSrcE = 0b10;
    top->eval();

    // 4. Check
    EXPECT_EQ(top->FlushD, 1);
    EXPECT_EQ(top->FlushE, 1);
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