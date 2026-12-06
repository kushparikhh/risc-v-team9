/*
 *  Verifies the 2-bit branch predictor, exits with a 0 on success.
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class BranchPredictorTestbench : public BaseTestbench
{
protected:
    void tick()
    {
        top->clk = 0;
        top->eval();
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
    }

    void branch(unsigned int pc, bool taken, unsigned int target)
    {
        top->update_en = 1;
        top->pc_e = pc;
        top->taken_e = taken;
        top->target_e = target;
        tick();
        top->update_en = 0;
    }

    void initializeInputs() override
    {
        top->pc_f = 0;
        top->update_en = 0;
        top->pc_e = 0;
        top->taken_e = 0;
        top->target_e = 0;
        top->rst = 1;
        tick();
        top->rst = 0;
    }
};

TEST_F(BranchPredictorTestbench, ResetPredictsNotTakenTest)
{
    top->pc_f = 0x14;
    top->eval();
    EXPECT_EQ(top->predict_taken, 0);
}

TEST_F(BranchPredictorTestbench, LearnsTakenTest)
{
    branch(0x14, 1, 0x40);   // 01 -> 10
    top->pc_f = 0x14;
    top->eval();
    EXPECT_EQ(top->predict_taken, 1);
    EXPECT_EQ(top->predict_target, 0x40);
}

TEST_F(BranchPredictorTestbench, SaturatesTest)
{
    for (int i = 0; i < 5; i++)
        branch(0x14, 1, 0x40);   // stuck at 11
    branch(0x14, 0, 0x40);       // 11 -> 10
    top->pc_f = 0x14;
    top->eval();
    EXPECT_EQ(top->predict_taken, 1);
}

TEST_F(BranchPredictorTestbench, SwitchesAfterTwoMissesTest)
{
    branch(0x14, 1, 0x40);
    branch(0x14, 1, 0x40);   // 11
    branch(0x14, 0, 0x40);
    branch(0x14, 0, 0x40);   // 01
    top->pc_f = 0x14;
    top->eval();
    EXPECT_EQ(top->predict_taken, 0);
}

TEST_F(BranchPredictorTestbench, TagMismatchTest)
{
    branch(0x14, 1, 0x40);
    top->pc_f = 0x54;        // same row, tag 1
    top->eval();
    EXPECT_EQ(top->predict_taken, 0);
}

TEST_F(BranchPredictorTestbench, NoUpdateWhenDisabledTest)
{
    top->pc_e = 0x14;
    top->taken_e = 1;
    top->target_e = 0x40;
    tick();                  // update_en still 0
    top->pc_f = 0x14;
    top->eval();
    EXPECT_EQ(top->predict_taken, 0);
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