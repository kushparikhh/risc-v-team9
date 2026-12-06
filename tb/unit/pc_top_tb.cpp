/*
 *  Verifies the results of the PC block (Fetch stage), exits with a 0 on success.
 *  PCSrcE: 00 = PC+4, 01 = PCTargetE (branch/jal), 10 = ALUResultE (jalr)
 *  en: 1 = PC updates, 0 = PC holds (load-use stall)
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class PcTopTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->rst = 0;
        top->en = 1;
        top->PCSrcE = 0;
        top->PCTargetE = 0;
        top->ALUResultE = 0;
        //output PCF, PCPlus4F
    }

    void tick()
    {
        top->clk = 0;
        top->eval();
        top->clk = 1;
        top->eval();          // rising edge: PC updates
        top->clk = 0;
        top->eval();
    }

    void reset()
    {
        top->eval();
        top->rst = 1;
        top->eval();          // rising edge on rst: PC goes to 0xBFC00000
        top->rst = 0;
        top->eval();
    }
};

TEST_F(PcTopTestbench, ResetTest)
{
    // 1. Reset the PC
    reset();

    // 2. Check it starts at the beginning of instruction memory
    EXPECT_EQ(top->PCF, 0xBFC00000);
}

TEST_F(PcTopTestbench, PlusFourTest)
{
    // 1. Reset, then one normal step
    reset();
    top->PCSrcE = 0b00;
    tick();

    // 2. Check PC moved on by 4
    EXPECT_EQ(top->PCF, 0xBFC00004);
    EXPECT_EQ(top->PCPlus4F, 0xBFC00008);
}

TEST_F(PcTopTestbench, BranchTakenTest)
{
    // 1. Reset, then take a branch (target is computed in Execute: PCE + ImmExtE)
    reset();
    top->PCSrcE = 0b01;
    top->PCTargetE = 0xBFC00010;
    tick();

    // 2. Check PC = branch target
    EXPECT_EQ(top->PCF, 0xBFC00010);
}

TEST_F(PcTopTestbench, BranchBackwardsTest)
{
    // 1. Reset, step forward twice
    reset();
    top->PCSrcE = 0b00;
    tick();
    tick();

    // 2. Branch back to the start (like a loop)
    top->PCSrcE = 0b01;
    top->PCTargetE = 0xBFC00000;
    tick();

    // 3. Check we are back at the start
    EXPECT_EQ(top->PCF, 0xBFC00000);
}

TEST_F(PcTopTestbench, JalrTest)
{
    // 1. Reset, then jump to an odd ALU address
    reset();
    top->PCSrcE = 0b10;
    top->ALUResultE = 0xBFC00101;
    tick();

    // 2. Check bit 0 was cleared
    EXPECT_EQ(top->PCF, 0xBFC00100);
}

TEST_F(PcTopTestbench, StallHoldsPcTest)
{
    // 1. Reset, one normal step
    reset();
    top->PCSrcE = 0b00;
    tick();
    EXPECT_EQ(top->PCF, 0xBFC00004);

    // 2. Stall (en = 0) for two cycles
    top->en = 0;
    tick();
    tick();

    // 3. Check PC held its value
    EXPECT_EQ(top->PCF, 0xBFC00004);

    // 4. Release the stall
    top->en = 1;
    tick();

    // 5. Check PC moves on again
    EXPECT_EQ(top->PCF, 0xBFC00008);
}

TEST_F(PcTopTestbench, ResetDuringStallTest)
{
    // 1. Step forward, then stall
    reset();
    tick();
    top->en = 0;

    // 2. Reset must still win over the stall
    reset();

    // 3. Check
    EXPECT_EQ(top->PCF, 0xBFC00000);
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