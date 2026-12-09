/*
 *  Verifies the binary to BCD converter, exits with a 0 on success.
 *  BCD = {thousands, hundreds, tens, units}, 4 bits each.
 *  Example: x = 1234 -> BCD = 0x1234
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class Bin2BcdTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->x = 0;
        //output BCD
    }

    // Rebuild the decimal value from the 4 BCD digits
    int bcdToInt(unsigned int bcd)
    {
        return ((bcd >> 12) & 0xF) * 1000 + ((bcd >> 8) & 0xF) * 100
             + ((bcd >> 4) & 0xF) * 10 + (bcd & 0xF);
    }

    // 1 if every digit is a valid BCD digit (0-9)
    bool digitsValid(unsigned int bcd)
    {
        for (int d = 0; d < 4; d++)
        {
            if (((bcd >> (4 * d)) & 0xF) > 9) return false;
        }
        return true;
    }
};

TEST_F(Bin2BcdTestbench, ZeroTest)
{
    // 1. Convert 0
    top->x = 0;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->BCD, 0x0000);
}

TEST_F(Bin2BcdTestbench, SingleDigitTest)
{
    // 1. Convert 7
    top->x = 7;
    top->eval();

    // 2. Check: only the units digit is set
    EXPECT_EQ(top->BCD, 0x0007);
}

TEST_F(Bin2BcdTestbench, CorrectionNeededTest)
{
    // 1. Convert 15 (binary 1111): the units digit passes 5 and needs the +3 correction
    top->x = 15;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->BCD, 0x0015);
}

TEST_F(Bin2BcdTestbench, FourDigitTest)
{
    // 1. Convert 1234
    top->x = 1234;
    top->eval();

    // 2. Check: each hex digit of BCD reads as the decimal digit
    EXPECT_EQ(top->BCD, 0x1234);
}

TEST_F(Bin2BcdTestbench, MaxPriceTest)
{
    // 1. Convert 1100, the highest price the feed can reach
    top->x = 1100;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->BCD, 0x1100);
}

TEST_F(Bin2BcdTestbench, MaxValueTest)
{
    // 1. Convert 9999, the largest value 4 digits can show
    top->x = 9999;
    top->eval();

    // 2. Check
    EXPECT_EQ(top->BCD, 0x9999);
}

TEST_F(Bin2BcdTestbench, AllValuesTest)
{
    // 1. Convert every value from 0 to 9999
    int errors = 0;
    for (int v = 0; v <= 9999; v++)
    {
        top->x = v;
        top->eval();

        // 2. Check: valid digits that read back as the input
        if (!digitsValid(top->BCD) || bcdToInt(top->BCD) != v) errors++;
    }
    EXPECT_EQ(errors, 0);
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