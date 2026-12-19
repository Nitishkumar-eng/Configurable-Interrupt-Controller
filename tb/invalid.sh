#!/usr/bin/env bash
set -eu
for config in N=0 N=33 P=0 P=9; do
    # shellcheck disable=SC2086
    $IVERILOG -g2012 -s irq_ctrl -Pirq_ctrl."$config" -o build/invalid rtl/irq_ctrl.sv
    if $VVP build/invalid > build/invalid.log 2>&1; then
        echo "Unexpected success for $config" >&2
        exit 1
    fi
    grep -q 'Expected N=1..32' build/invalid.log
done
echo "PASS invalid parameters"
