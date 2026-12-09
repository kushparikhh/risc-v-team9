#include <cstdlib>
#include <utility>
#include <iostream>
#include "cpu_testbench.h"

#define CYCLES 10000

TEST_F(CpuTestbench, TestAddiBne)
{
    setupTest("1_addi_bne");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 254);
}

TEST_F(CpuTestbench, TestLiAdd)
{
    setupTest("2_li_add");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 1000);
}

TEST_F(CpuTestbench, TestLbuSb)
{
    setupTest("3_lbu_sb");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 300);
}

TEST_F(CpuTestbench, TestJalRet)
{
    setupTest("4_jal_ret");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 53);
}

TEST_F(CpuTestbench, TestPdf)
{
    setupTest("5_pdf");
    setData("reference/gaussian.mem");
    initSimulation();
    runSimulation(CYCLES * 100);
    EXPECT_EQ(top_->a0, 15363);
}

TEST_F(CpuTestbench, TestBranches)
{
    setupTest("6_branches");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 255);  
    // 8 branch checks, each adds a power of 2
}

TEST_F(CpuTestbench, TestLoadStore)
{
    setupTest("7_load_stores");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 63);   // 6 load/store checks, each adds a power of 2
}

TEST_F(CpuTestbench, TestAuipc)
{
    setupTest("8_auipc");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 4100);   // (PC+4 + 0x1000) - PC
}

TEST_F(CpuTestbench, TestForwarding)
{
    setupTest("9_forwarding");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 30);   // back-to-back dependencies, needs forwarding when pipelined
}

TEST_F(CpuTestbench, TestLoadUse)
{
    setupTest("10_load_use");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 38);   // 18 + 10 + 1 + 9, only if every load-use gets the new value
}

TEST_F(CpuTestbench, TestFlush)
{
    setupTest("11_flush");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 31);   // 1 + 2 + 4 + 8 + 16, only if every wrong-path instruction is flushed
}


TEST_F(CpuTestbench, TestCache)
{
    setupTest("12_cache");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 15);   // 4 cache checks, each adds a power of 2
}

TEST_F(CpuTestbench, TestTinyML)
{
    setupTest("14_tinyml");
    setData("reference/tinyml.mem");
    initSimulation();
    runSimulation(CYCLES * 10);
    EXPECT_EQ(top_->a0, 9);   // 9 of the 10 test images guessed right, same as python
}


TEST_F(CpuTestbench, TestPdfCycles)
{
    setupTest("5_pdf");
    setData("reference/gaussian.mem");
    initSimulation();

    int cycles = 0;
    while (top_->a0 != 15363 && cycles < CYCLES * 100)
    {
        runSimulation(1);
        cycles++;
    }
    std::cout << "pdf cycles: " << cycles << std::endl;

    EXPECT_EQ(top_->a0, 15363);   // same answer as TestPdf, but also reports how long it took
}

TEST_F(CpuTestbench, TestMExtension)
{
    setupTest("13_m_extension");
    initSimulation();
    runSimulation(CYCLES);

    EXPECT_EQ(top_->a0, 255);
}


TEST_F(CpuTestbench, TestTinyMLCycles)
{
    setupTest("14_tinyml");
    setData("reference/tinyml.mem");
    initSimulation();

    int cycles = 0;
    while (top_->a0 != 9 && cycles < CYCLES * 100)
    {
        runSimulation(1);
        cycles++;
    }
    std::cout << "tinyml mac4 cycles: " << cycles << std::endl;

    EXPECT_EQ(top_->a0, 9);
}

TEST_F(CpuTestbench, TestTinyMLSoftCycles)
{
    setupTest("16_tinyml_soft");
    setData("reference/tinyml.mem");
    initSimulation();

    int cycles = 0;
    while (top_->a0 != 9 && cycles < CYCLES * 100)
    {
        runSimulation(1);
        cycles++;
    }
    std::cout << "tinyml software cycles: " << cycles << std::endl;

    EXPECT_EQ(top_->a0, 9);
}

TEST_F(CpuTestbench, TestICache)
{
    setupTest("15_icache");
    initSimulation();
    runSimulation(CYCLES);
    EXPECT_EQ(top_->a0, 15);
}

int main(int argc, char **argv)
{
    testing::InitGoogleTest(&argc, argv);
    auto res = RUN_ALL_TESTS();
    return res;
}
