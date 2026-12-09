#include "Vdut.h"
#include "verilated.h"
#include <cstdio>
#include <cstdint>


    // 128 KiB of simulated main memory
uint8_t memory[131072] = {};

// Read a 32-bit word (little-endian)
uint32_t memory_read(uint32_t address) {
    return uint32_t(memory[address]) | (uint32_t(memory[address + 1]) << 8) | (uint32_t(memory[address + 2]) << 16) | (uint32_t(memory[address + 3]) << 24);
}

// Write a byte, halfword or word
void memory_write(uint32_t address, uint32_t data, uint32_t funct3) {
    int bytes = 0;

    if (funct3 == 0b000) bytes = 1;
    else if (funct3 == 0b001) bytes = 2;
    else if (funct3 == 0b010) bytes = 4;

    for (int i = 0; i < bytes; i++) {
        memory[address + i] = (data >> (8 * i)) & 0xFF;
    }
}

// Evaluate the cache and provide the requested memory word
void update_memory(Vdut& dut) {
    dut.eval();
    dut.memory_read_data = memory_read(dut.memory_address);
    dut.eval();
}

// Simulate one complete clock cycle
void tick(Vdut& dut) {
    // Clock low: prepare memory read data
    dut.clk = 0;
    update_memory(dut);

    // Remember any store requested by L2
    bool write = dut.memory_write_enable;
    uint32_t addr = dut.memory_address;
    uint32_t data = dut.memory_write_data;
    uint32_t size = dut.memory_funct3;

    // Rising clock edge
    dut.clk = 1;
    dut.eval();

    // Main memory performs writes on the rising edge
    if (write) {
        memory_write(addr, data, size);
    }

    // Update combinational memory reads
    update_memory(dut);

    // Return clock to low
    dut.clk = 0;
    update_memory(dut);
}


int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Vdut dut;

    memory_write(0x40, 0x11223344, 0b010);
    memory_write(0x44, 0x55667788, 0b010);
    memory_write(0x48, 0x99AABBCC, 0b010);
    memory_write(0x4C, 0xDDEEFF00, 0b010);

    // Initialise inputs
    dut.clk = 0;
    dut.rst = 1;
    dut.req = 0;
    dut.write_enable = 0;
    dut.address = 0;
    dut.funct3 = 0b010; // 32-bit word
    dut.write_data = 0;
    dut.memory_read_data = 0;

    tick(dut);
    dut.rst = 0;

    // TEST 1: Read miss and refill
    dut.req = 1;
    dut.address = 0x40;
    update_memory(dut);

    if (dut.ready) {
        printf("FAIL: Expected initial cache miss\n");
        return 1;
    }

    int cycles = 0;
    while (!dut.ready && cycles < 12) {
        tick(dut);
        cycles++;
    }

    if (!dut.ready || dut.read_data != 0x11223344) {
        printf("FAIL: Read miss or refill\n");
        return 1;
    }

    printf("PASS: Read miss and refill\n");

    // TEST 2: Read hit in the same cache line
    dut.address = 0x44;
    update_memory(dut);

    if (!dut.ready || dut.read_data != 0x55667788) {
        printf("FAIL: Expected read hit\n");
        return 1;
    }

    printf("PASS: Read hit\n");

    // TEST 3: Store hit and write-through
    dut.address = 0x40;
    dut.write_enable = 1;
    dut.write_data = 0xDEADBEEF;
    dut.funct3 = 0b010; // Store word

    update_memory(dut);

    // Check that L2 accepts the store and forwards it
    if (!dut.ready ||
        !dut.memory_write_enable ||
        dut.memory_address != 0x40 ||
        dut.memory_write_data != 0xDEADBEEF ||
        dut.memory_funct3 != 0b010) {

        printf("FAIL: Store was not forwarded correctly\n");
        return 1;
    }

    // Execute the store
    tick(dut);

    if (memory_read(0x40) != 0xDEADBEEF) {
        printf("FAIL: Write-through did not update main memory\n");
        return 1;
    }

    printf("PASS: Write-through to main memory\n");

    // Read the same address again
    dut.write_enable = 0;
    update_memory(dut);

    if (!dut.ready || dut.read_data != 0xDEADBEEF) {
        printf("FAIL: Cached data not updated after store\n");
        return 1;
    }

    printf("PASS: Store hit\n");

    // TEST 4: Write miss does not allocate a cache line
    dut.req = 1;
    dut.write_enable = 1;
    dut.address = 0x80;  // Address not previously cached
    dut.write_data = 0xCAFEBABE;
    dut.funct3 = 0b010;

    update_memory(dut);

    // The store should be accepted and forwarded to memory
    if (!dut.ready ||
        !dut.memory_write_enable ||
        dut.memory_address != 0x80 ||
        dut.memory_write_data != 0xCAFEBABE) {

        printf("FAIL: Write miss not forwarded correctly\n");
        return 1;
    }

    tick(dut);

    // Read the same address
    dut.write_enable = 0;
    update_memory(dut);

    // This should be a miss because the store did not allocate a line
    if (dut.ready) {
        printf("FAIL: Write miss incorrectly allocated a cache line\n");
        return 1;
    }

    printf("PASS: Write miss does not allocate\n");

    // Helper: return number of cycles spent waiting for a load
    auto load_cycles = [&](uint32_t addr) -> int {
        dut.req = 1;
        dut.write_enable = 0;
        dut.funct3 = 0b010;
        dut.address = addr;
        update_memory(dut);

        int cycles = 0;

        while (!dut.ready && cycles < 12) {
            tick(dut);
            cycles++;
        }

        if (!dut.ready)
            return -1; // Timeout

        tick(dut); // Complete access and update PLRU
        dut.req = 0;
        update_memory(dut);

        return cycles;
    };

    // TEST 5: Four blocks fit into one set
    if (load_cycles(0x100) <= 0 ||
        load_cycles(0x900) <= 0 ||
        load_cycles(0x1100) <= 0 ||
        load_cycles(0x1900) <= 0) {

        printf("FAIL: Expected four initial cache misses\n");
        return 1;
    }

    // All four should now be cached
    if (load_cycles(0x100) != 0 ||
        load_cycles(0x900) != 0 ||
        load_cycles(0x1100) != 0 ||
        load_cycles(0x1900) != 0) {

        printf("FAIL: Four-way associativity\n");
        return 1;
    }

    printf("PASS: Four-way associativity\n");

    // TEST 6: Pseudo-LRU eviction
    // Reset the cache to establish a predictable access order
    dut.req = 0;
    dut.rst = 1;
    tick(dut);
    dut.rst = 0;

    // Fill ways 0, 1, 2 and 3
    load_cycles(0x100);  // A
    load_cycles(0x900);  // B
    load_cycles(0x1100); // C
    load_cycles(0x1900); // D

    // Access A again, making it recently used
    load_cycles(0x100);

    // E should replace C (way 2)
    if (load_cycles(0x2100) <= 0) {
        printf("FAIL: Expected miss for fifth block\n");
        return 1;
    }

    // A, B and D should remain cached; C should be evicted
    if (load_cycles(0x100) != 0 ||
        load_cycles(0x900) != 0 ||
        load_cycles(0x1900) != 0 ||
        load_cycles(0x1100) <= 0) {

        printf("FAIL: Pseudo-LRU replacement\n");
        return 1;
    }

    printf("PASS: Pseudo-LRU eviction\n");

    // TEST 7: Byte store updates only one byte

    // Reset cache to avoid stale cached data
    dut.req = 0;
    dut.rst = 1;
    tick(dut);
    dut.rst = 0;

    // Initialise main memory
    memory_write(0x40, 0x11223344, 0b010);

    // Load the line into L2
    if (load_cycles(0x40) <= 0) {
        printf("FAIL: Expected initial read miss\n");
        return 1;
    }

    // Store 0xAA at byte address 0x41
    dut.req = 1;
    dut.write_enable = 1;
    dut.address = 0x41;
    dut.write_data = 0xAA;
    dut.funct3 = 0b000;

    update_memory(dut);

    if (!dut.ready) {
        printf("FAIL: Byte store not accepted\n");
        return 1;
    }

    tick(dut);

    // Read the full word back
    dut.write_enable = 0;
    dut.address = 0x40;
    dut.funct3 = 0b010;
    update_memory(dut);

    if (!dut.ready ||
        dut.read_data != 0x1122AA44 ||
        memory_read(0x40) != 0x1122AA44) {

        printf("FAIL: Byte store corrupted data\n");
        return 1;
    }

    printf("PASS: Byte store\n");


    // TEST 8: Halfword store updates exactly two bytes

    // Reset the cache
    dut.req = 0;
    dut.rst = 1;
    tick(dut);
    dut.rst = 0;

    // Initialise main memory
    memory_write(0x40, 0x11223344, 0b010);

    // Load the cache line
    if (load_cycles(0x40) <= 0) {
        printf("FAIL: Expected initial read miss\n");
        return 1;
    }

    // Store 0xBEEF at address 0x42
    dut.req = 1;
    dut.write_enable = 1;
    dut.address = 0x42;
    dut.write_data = 0xBEEF;
    dut.funct3 = 0b001; // Store halfword

    update_memory(dut);

    if (!dut.ready) {
        printf("FAIL: Halfword store not accepted\n");
        return 1;
    }

    tick(dut);

    // Read the complete word
    dut.write_enable = 0;
    dut.address = 0x40;
    dut.funct3 = 0b010;
    update_memory(dut);

    if (!dut.ready ||
        dut.read_data != 0xBEEF3344 ||
        memory_read(0x40) != 0xBEEF3344) {

        printf("FAIL: Halfword store corrupted data\n");
        return 1;
    }

    printf("PASS: Halfword store\n");


    dut.req = 0;
    dut.final();

    printf("All initial L2 tests passed\n");
    return 0;
}
