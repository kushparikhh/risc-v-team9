/*
 *  Verifies the results of the control unit, exits with a 0 on success.
 *  Each test sets an opcode (plus funct3/funct7) and checks the control signals.
 *  Updated to work with the pipelined version. Branch decisions are made in Execute 
 *  Stage so CU only outputs corresponding flags
 */

#include "base_testbench.h"

Vdut *top;
VerilatedVcdC *tfp;
unsigned int ticks = 0;

class ControlUnitTestbench : public BaseTestbench
{
protected:
    void initializeInputs() override
    {
        top->op = 0;
        top->funct3 = 0;
        top->funct7 = 0;
        //output ResultSrc, MemWrite, ALUControl, ALUSrcA, ALUSrcB, ImmSrc, RegWrite, Branch, Jump, Jalr
    }
};

TEST_F(ControlUnitTestbench, LoadTest)
{
    // 1. lw: opcode 0000011
    top->op = 0b0000011;
    top->funct3 = 0b010;
    top->eval();

    // 2. Check: write register, use immediate, result from memory, ALU adds
    EXPECT_EQ(top->RegWrite, 1);
    EXPECT_EQ(top->ALUSrcB, 1);
    EXPECT_EQ(top->ResultSrc, 0b01);
    EXPECT_EQ(top->MemWrite, 0);
    EXPECT_EQ(top->ALUControl, 0b0000);
    EXPECT_EQ(top->Branch, 0);
    EXPECT_EQ(top->Jump, 0);
}

TEST_F(ControlUnitTestbench, StoreTest)
{
    // 1. sw: opcode 0100011
    top->op = 0b0100011;
    top->funct3 = 0b010;
    top->eval();

    // 2. Check: write memory, not a register, S-type immediate
    EXPECT_EQ(top->MemWrite, 1);
    EXPECT_EQ(top->RegWrite, 0);
    EXPECT_EQ(top->ALUSrcB, 1);
    EXPECT_EQ(top->ImmSrc, 0b001);
}

TEST_F(ControlUnitTestbench, RTypeAddSubTest)
{
    // 1. add: opcode 0110011, funct3 000, funct7 0
    top->op = 0b0110011;
    top->funct3 = 0b000;
    top->funct7 = 0;
    top->eval();

    // 2. Check: add, use register not immediate
    EXPECT_EQ(top->RegWrite, 1);
    EXPECT_EQ(top->ALUSrcB, 0);
    EXPECT_EQ(top->ALUControl, 0b0000);

    // 3. sub: same but funct7[5] = 1
    top->funct7 = 0b0100000;
    top->eval();

    // 4. Check
    EXPECT_EQ(top->ALUControl, 0b0001);
}

TEST_F(ControlUnitTestbench, AddiNotSubTest)
{
    // 1. addi with instruction bit 30 set (funct7[5] = 1)
    // This must still decode as addition, not subtraction
    top->op = 0b0010011;
    top->funct3 = 0b000;
    top->funct7 = 0b0100000;
    top->eval();

    // 2. Check: must still be add, not sub
    EXPECT_EQ(top->ALUControl, 0b0000);
    EXPECT_EQ(top->ALUSrcB, 1);
}

TEST_F(ControlUnitTestbench, BranchTest)
{
    // 1. beq: opcode 1100011, funct3 000
    top->op = 0b1100011;
    top->funct3 = 0b000;
    top->eval();

    // 2. Check: branch flag set, no register write, B-type immediate, ALU subtracts
    EXPECT_EQ(top->Branch, 1);
    EXPECT_EQ(top->Jump, 0);
    EXPECT_EQ(top->Jalr, 0);
    EXPECT_EQ(top->RegWrite, 0);
    EXPECT_EQ(top->MemWrite, 0);
    EXPECT_EQ(top->ImmSrc, 0b010);
    EXPECT_EQ(top->ALUControl, 0b0001);

    // 3. bne also uses sub
    top->funct3 = 0b001;
    top->eval();

    // 4. Check
    EXPECT_EQ(top->Branch, 1);
    EXPECT_EQ(top->ALUControl, 0b0001);
}

TEST_F(ControlUnitTestbench, BranchCompareOpTest)
{
    // 1. blt / bge use slt
    top->op = 0b1100011;
    top->funct3 = 0b100;
    top->eval();
    EXPECT_EQ(top->ALUControl, 0b1000);

    top->funct3 = 0b101;
    top->eval();
    EXPECT_EQ(top->ALUControl, 0b1000);

    // 2. bltu / bgeu use sltu
    top->funct3 = 0b110;
    top->eval();
    EXPECT_EQ(top->ALUControl, 0b1001);

    top->funct3 = 0b111;
    top->eval();
    EXPECT_EQ(top->ALUControl, 0b1001);
}

TEST_F(ControlUnitTestbench, JalJalrTest)
{
    // 1. jal: opcode 1101111
    top->op = 0b1101111;
    top->eval();

    // 2. Check: jump (not jalr), save PC+4, J-type immediate
    EXPECT_EQ(top->Jump, 1);
    EXPECT_EQ(top->Jalr, 0);
    EXPECT_EQ(top->Branch, 0);
    EXPECT_EQ(top->ResultSrc, 0b10);
    EXPECT_EQ(top->RegWrite, 1);
    EXPECT_EQ(top->ImmSrc, 0b011);

    // 3. jalr: opcode 1100111
    top->op = 0b1100111;
    top->eval();

    // 4. Check: jump to ALU result (Jalr flag), save PC+4
    EXPECT_EQ(top->Jump, 1);
    EXPECT_EQ(top->Jalr, 1);
    EXPECT_EQ(top->ResultSrc, 0b10);
    EXPECT_EQ(top->ALUSrcB, 1);
}

TEST_F(ControlUnitTestbench, LuiTest)
{
    // 1. lui: opcode 0110111
    top->op = 0b0110111;
    top->eval();

    // 2. Check: write the immediate straight into the register, U-type
    EXPECT_EQ(top->RegWrite, 1);
    EXPECT_EQ(top->ResultSrc, 0b11);
    EXPECT_EQ(top->ImmSrc, 0b100);
    EXPECT_EQ(top->MemWrite, 0);
}

TEST_F(ControlUnitTestbench, AuipcTest)
{
    // 1. auipc: opcode 0010111
    top->op = 0b0010111;
    top->eval();

    // 2. Check: ALU adds PC + U-type immediate, result written to register
    EXPECT_EQ(top->RegWrite, 1);
    EXPECT_EQ(top->ImmSrc, 0b100);
    EXPECT_EQ(top->ALUSrcA, 1);      // first ALU input = PC
    EXPECT_EQ(top->ALUSrcB, 1);      // second ALU input = immediate
    EXPECT_EQ(top->ALUControl, 0b0000);
    EXPECT_EQ(top->ResultSrc, 0b00);
    EXPECT_EQ(top->MemWrite, 0);

    // 3. A normal addi must NOT use the PC
    top->op = 0b0010011;
    top->eval();

    // 4. Check
    EXPECT_EQ(top->ALUSrcA, 0);
}

TEST_F(ControlUnitTestbench, MExtensionDecodeTest)
{
    // All M-extension instructions use the R-type opcode
    // and funct7 = 0000001
    top->op = 0b0110011;
    top->funct7 = 0b0000001;

    // Check all eight M-extension operations
    for (int i = 0; i < 8; i++) {
        top->funct3 = i;
        top->eval();

        EXPECT_EQ(top->ALUControl, 10 + i);
        EXPECT_EQ(top->RegWrite, 1);
        EXPECT_EQ(top->ALUSrcB, 0);
        EXPECT_EQ(top->MemWrite, 0);
    }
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