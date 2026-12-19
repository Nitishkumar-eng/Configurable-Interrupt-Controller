#!/bin/bash
set -eu
mkdir -p build
for n in 1 3 8; do
    yosys -ql build/proof$n.log -p "
        read_verilog -formal -sv rtl/irq_ctrl.sv
        chparam -set N $n -set P 3 irq_ctrl
        prep -top irq_ctrl
        memory_map; opt; async2sync; chformal -lower
        sat -verify -prove-asserts -tempinduct -seq 2 -maxsteps 6"
    grep -q 'Induction step proven: SUCCESS' build/proof$n.log
    echo "PASS safety induction N=$n P=3"
done
