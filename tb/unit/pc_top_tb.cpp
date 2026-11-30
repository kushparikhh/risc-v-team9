/*
 *  Verifies the results of the PC block, exits with a 0 on success.
 *  PCSrc: 00 = PC+4, 01 = PC+ImmExt (branch/jal), 10 = ALUResult (jalr)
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
        top->PCSrc = 0;
        top->ImmExt = 0;
        top->ALUResult = 0;
        //output PC, PCPlus4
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
    EXPECT_EQ(top->PC, 0xBFC00000);
}

TEST_F(PcTopTestbench, PlusFourTest)
{
    // 1. Reset, then one normal step
    reset();
    top->PCSrc = 0b00;
    tick();

    // 2. Check PC moved on by 4
    EXPECT_EQ(top->PC, 0xBFC00004);
    EXPECT_EQ(top->PCPlus4, 0xBFC00008);
}

TEST_F(PcTopTestbench, BranchTakenTest)
{
    // 1. Reset, then branch forward by 16
    reset();
    top->PCSrc = 0b01;
    top->ImmExt = 16;
    tick();

    // 2. Check PC = old PC + 16
    EXPECT_EQ(top->PC, 0xBFC00010);
}

TEST_F(PcTopTestbench, BranchBackwardsTest)
{
    // 1. Reset, step forward twice
    reset();
    top->PCSrc = 0b00;
    tick();
    tick();

    // 2. Branch back by 8 (negative immediate, like a loop)
    top->PCSrc = 0b01;
    top->ImmExt = -8;
    tick();

    // 3. Check we are back at the start
    EXPECT_EQ(top->PC, 0xBFC00000);
}

TEST_F(PcTopTestbench, JalrTest)
{
    // 1. Reset, then jump to an odd ALU address
    reset();
    top->PCSrc = 0b10;
    top->ALUResult = 0xBFC00101;
    tick();

    // 2. Check bit 0 was cleared
    EXPECT_EQ(top->PC, 0xBFC00100);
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