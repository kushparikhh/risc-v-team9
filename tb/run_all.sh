#!/bin/bash
# Runs every test: unit tests, then the 5 CPU test programs.
# Usage (from the repo root or tb/): ./tb/run_all.sh

cd "$(dirname "$0")"
total=0
git restore program.hex  #imem_tb needs its own test program.hex
# 1. Unit tests (one doit.sh run per file in unit/)
for test in unit/*_tb.cpp
do
    echo "=== Unit test: $test ==="
    ./doit.sh "$test" || total=$((total + 1))
done

# 2. CPU tests (verify.cpp runs the 5 asm programs on top.sv)
echo "=== CPU tests: tests/verify.cpp ==="
./doit.sh tests/verify.cpp || total=$((total + 1))

# 3. Final verdict
if [ $total -eq 0 ]; then
    echo "ALL TESTS PASSED"
else
    echo "$total test file(s) FAILED"
fi
exit $total


