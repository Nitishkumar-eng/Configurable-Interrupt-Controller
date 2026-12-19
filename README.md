# Configurable interrupt controller

[![Regression](https://github.com/Nitishkumar-eng/Configurable-Interrupt-Controller/actions/workflows/verify.yml/badge.svg)](https://github.com/Nitishkumar-eng/Configurable-Interrupt-Controller/actions/workflows/verify.yml) [![MIT](https://img.shields.io/badge/license-MIT-087f70)](LICENSE)

**57,304 cycles checked · 1,537 successful claims · 6 synthesis configurations**

A SystemVerilog peripheral collects up to 32 synchronous interrupt sources and presents one interrupt line to a CPU. Software programs trigger modes, priorities, enables and a shared threshold over a 32-bit APB4 interface. A read claims the highest-ranked eligible source. A write completes it.

[RTL](rtl/irq_ctrl.sv) · [Register map](#register-map) · [Python reference](tb/model.py) · [Results](reports/results.txt) · [Reproduce](#reproduce)

## Architecture

```mermaid
flowchart TD
    S["Synchronous sources"] --> T["Edge or level capture"]
    B["APB4 register decode"] -->|Mode| T
    B -->|Set or clear| Q["Pending bits"]
    T --> Q
    Q --> E["Eligibility filter"]
    B -->|Enable| E
    A["In-service bits"] -->|Exclude active IDs| E
    E --> R["Priority selection"]
    B -->|Priorities and threshold| R
    R --> O["IRQ and source ID"]
    R --> C["Claim and complete"]
    B --> C
    C --> A
    C -->|Consume pending| Q
    C -->|Recheck level| T
```

The default configuration uses eight sources and three priority bits. Set `N` from 1 to 32 and `P` from 1 to 8. Source ID 1 maps to bit 0. Zero means no winner. The highest priority strictly above the threshold wins, with the lowest ID breaking ties. Priority zero disables delivery. Masking suppresses delivery but preserves pending events.

## What happens when an edge arrives during service?

![Sampled edge during service and redelivery after completion](reports/wave.svg)

The first claim at cycle 9 marks ID 1 active. A new edge at cycle 10 sets pending again. A claim while it is active returns zero. Completion at cycle 15 releases the ID, so IRQ returns at cycle 16. The next claim succeeds at cycle 17. [Sampled values](reports/samples.csv)

Each source can queue one pending indication alongside an active claim. Multiple edges while already pending coalesce. A new edge wins against a simultaneous claim or clear. A level that remains asserted at completion becomes pending again. Clear the peripheral's interrupt condition before completing a level interrupt.

## Register map

Offsets are byte addresses in a 256-byte window. All registers reset to zero. Writes respect PSTRB. Unimplemented upper bits read zero. Software should change trigger mode while the source is inactive.

| Offset | Access | Register | Behavior |
| --- | --- | --- | --- |
| 0x00 | RW | Enable | One bit per source |
| 0x04 | RW | Mode | 0 active high, 1 rising edge |
| 0x08 | RO | Pending | Includes queued events for active IDs |
| 0x0C | RO | Active | Claimed IDs awaiting completion |
| 0x10 | RW | Threshold | Low P bits, strict comparison |
| 0x14 | RW | Claim / complete | Read to claim, write the active ID to complete |
| 0x18 | WO | Software set | Write ones to inject events |
| 0x1C | WO | Clear | Write ones to clear pending bits |
| 0x20 | RO | Peek | Read winning ID without consuming it |
| 0x40 + 4 × (ID − 1) | RW | Priority | Low P bits for each source |

The peripheral completes transfers without wait states. Only the access phase changes bus-controlled state. Unaligned or unmapped offsets, wrong-direction accesses and invalid completions assert PSLVERR. Completion requires byte lane 0 and a valid active ID in the strobed data. Hardware capture continues during bus errors. The arbiter uses the state immediately before the access edge. Simultaneous configuration writes take effect for subsequent arbitration.

### Firmware example

Assume the default build, a reset controller and a platform-provided base address. The example assigns ID 3 to a rising-edge source.

```c
#include <stdint.h>
void configure(volatile uint32_t *regs) {
    regs[0x04 / 4] = 1u << 2;
    regs[0x48 / 4] = 5;
    regs[0x10 / 4] = 2;
    regs[0x00 / 4] = 1u << 2;
}

void handle(volatile uint32_t *regs, void (*service)(uint32_t)) {
    uint32_t id = regs[0x14 / 4];
    if (id) {
        service(id);
        regs[0x14 / 4] = id;
    }
}
```

This is a custom single-target interrupt controller. It uses a compact register map and has no PLIC compatibility claim. The CPU supplies trap entry and return. Several IDs may be active concurrently. Firmware controls nesting and can raise the threshold during service. Fixed priority can starve lower-ranked sources. Inputs must already be synchronous to PCLK. Use a synchronizer or pulse handshake for external clock domains. PRESETn is active low and sampled on rising edges.

## Verification and synthesis

| Sources | Priority bits | Checked cycles | Claims | Completions | Generic cells |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1 | 9,254 | 35 | 35 | 482 |
| 3 | 2 | 9,306 | 132 | 132 | 661 |
| 8 | 3 | 9,406 | 248 | 246 | 1,193 |
| 16 | 3 | 9,566 | 315 | 305 | 1,835 |
| 32 | 3 | 9,886 | 402 | 378 | 3,320 |
| 32 | 8 | 9,886 | 405 | 384 | 4,770 |

The [testbench](tb/test.sv) checks the winner, IRQ, APB responses and internal pending and active sets against a Python model before and after state changes. Directed cases cover simultaneous events, ties, masks, threshold equality, completion errors and all 16 write strobes. Three seeds (17, 2027, 65537) each drive 1,500 randomized bus transactions per configuration. Reset between seeds and pending service at test end explain the difference between claims and completions. The [archived log](reports/results.txt) includes deliberately exercised error responses.

[Temporal induction](tb/prove.sh) checks safety for 1, 3 and 8 sources with three priority bits. Properties cover winner eligibility, priority and tie order, one-hot-or-zero claims, completion validity, reset, edge retention and level reassertion. These checks do not guarantee eventual service. Cell counts use Yosys generic synthesis without ABC mapping. No physical area, frequency or board measurements are implied.

## Reproduce

On Debian trixie install the tools and run from the repository root.

```bash
apt-get install -y make python3 iverilog yosys=0.52-2
make check
```

Run `make formal` for the induction checks alone. The full regression compares numerical results, samples and the rendered waveform with the archive. Open `build/controller.vcd` in GTKWave for the eight-source simulation. GitHub Actions uploads the trace and logs.
