/*
 *  Verifies the results of the data memory, exits with a 0 on success.
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class DataMemTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->clk = 0;
        top->WE = 0;
        top->funct3 = 0b010;   // word
        top->A = 0;
        top->WD = 0;
    }

    // one full clock cycle: stores happen on the rising edge
    void tick()
    {
        top->clk = 0;
        top->eval();
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
    }
};

// Store a word with sw, then load it back with lw
TEST_F(DataMemTestbench, WordStoreThenLoadTest)
{
    top->A = 0x100;
    top->WD = 0xDEADBEEF;
    top->funct3 = 0b010;
    top->WE = 1;
    tick();

    top->WE = 0;
    top->eval();

    EXPECT_EQ(top->RD, 0xDEADBEEF);
}

// Store a single byte with sb, then load it back with lbu
TEST_F(DataMemTestbench, ByteStoreThenLoadTest)
{
    top->A = 0x200;
    top->WD = 0xAB;
    top->funct3 = 0b000;
    top->WE = 1;
    tick();

    top->WE = 0;
    top->funct3 = 0b100;
    top->eval();

    EXPECT_EQ(top->RD, 0xAB);
}

// Little-endian: the lowest byte of a word is stored at the lowest address
TEST_F(DataMemTestbench, LittleEndianTest)
{
    top->A = 0x300;
    top->WD = 0x11223344;
    top->funct3 = 0b010;
    top->WE = 1;
    tick();

    top->WE = 0;
    top->funct3 = 0b100;
    top->eval();
    EXPECT_EQ(top->RD, 0x44);

    top->A = 0x303;
    top->eval();
    EXPECT_EQ(top->RD, 0x11);
}

// Nothing is written when WE = 0, so the old value stays
TEST_F(DataMemTestbench, WriteEnableIsZeroTest)
{
    top->A = 0x400;
    top->WD = 0x12345678;
    top->funct3 = 0b010;
    top->WE = 1;
    tick();

    top->WD = 0xFFFFFFFF;
    top->WE = 0;
    tick();

    EXPECT_EQ(top->RD, 0x12345678);
}

// sb only changes one byte and leaves the rest of the word alone
TEST_F(DataMemTestbench, ByteStoreLeavesNeighboursTest)
{
    top->A = 0x500;
    top->WD = 0xAABBCCDD;
    top->funct3 = 0b010;
    top->WE = 1;
    tick();

    top->WD = 0x11;
    top->funct3 = 0b000;
    tick();

    top->WE = 0;
    top->funct3 = 0b010;
    top->eval();

    EXPECT_EQ(top->RD, 0xAABBCC11);
}

// sb to the 3rd byte of a word lands in bits 23:16
TEST_F(DataMemTestbench, ByteAtOffsetTest)
{
    top->A = 0x600;
    top->WD = 0x00000000;
    top->funct3 = 0b010;
    top->WE = 1;
    tick();

    top->A = 0x602;
    top->WD = 0xCD;
    top->funct3 = 0b000;
    tick();

    top->WE = 0;
    top->A = 0x600;
    top->funct3 = 0b010;
    top->eval();

    EXPECT_EQ(top->RD, 0x00CD0000);
}

// lbu is unsigned, so a byte with its top bit set is padded with 0s, not 1s
TEST_F(DataMemTestbench, LbuZeroExtendsTest)
{
    top->A = 0x700;
    top->WD = 0x80;
    top->funct3 = 0b000;
    top->WE = 1;
    tick();

    top->WE = 0;
    top->funct3 = 0b100;
    top->eval();

    EXPECT_EQ(top->RD, 0x00000080);
}

// The last word in memory (0x1FFFC) can be stored and loaded
TEST_F(DataMemTestbench, TopOfMemoryTest)
{
    top->A = 0x1FFFC;
    top->WD = 0xCAFEF00D;
    top->funct3 = 0b010;
    top->WE = 1;
    tick();

    top->WE = 0;
    top->eval();

    EXPECT_EQ(top->RD, 0xCAFEF00D);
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