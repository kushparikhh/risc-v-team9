#include <cstdlib>
#include <utility>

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
    EXPECT_EQ(top_->a0, 255);   // 8 branch checks, each adds a power of 2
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

int main(int argc, char **argv)
{
    testing::InitGoogleTest(&argc, argv);
    auto res = RUN_ALL_TESTS();
    return res;
}
