# RTL to GDSII: 4x4 matrix multiplier on SKY130

A signed 8-bit 4x4 matrix multiplier (output-stationary systolic array) taken from Verilog to a checked GDSII
layout on the open SkyWater 130 nm process, using open-source tools only. Built with AI coding assistance.

| At 200 MHz (5 ns), typical corner, after layout | Before: `PIPE=0`, default mapping | After: `PIPE=2`, speed mapping |
|---|---|---|
| Worst setup slack | **-1.435 ns** (fails) | **+0.421 ns** (passes) |
| Worst hold slack | +0.250 ns | +0.194 ns |
| Flip-flops | 774 | 1,160 |
| Cell area after synthesis | 70,779 um2 | 96,720 um2 (+37 %) |
| Cell area after layout | 98,820 um2 | 103,816 um2 (+5 %) |
| Timing-repair buffers added by the tool | 2,022 | 326 |
| Routed wire length | 234,803 um | 295,601 um |
| Power (default activity) | 29.5 mW | 28.1 mW |
| Router, antenna and KLayout DRC violations | 0 | 0 |
| LVS | match | match |
| Simulation of the routed netlist | pass | pass |

![Finished layout](results/after_200MHz/layout_full.png)

## Design

- 16 processing elements. Rows of A move right, columns of B move down, and each element keeps its own running sum.
- Four input beats per matrix pair, 20-bit results, one result row per cycle, with a ready/valid style input.
- `PIPE` picks the processing-element version: 0 = one cycle, 1 = register after the multiplier, 2 = split multiplier.

## What closed the timing

Worst setup slack at 200 MHz, before layout (ideal clock, no wires), from [mini-sta](https://github.com/praneetpanwar444-gif/mini-sta):

| Processing element | Default mapping | Speed mapping |
|---|---|---|
| `PIPE=0`: multiply and add in one cycle | -1.27 ns (70,779 um2) | -1.28 ns (87,421 um2) |
| `PIPE=1`: register after the multiplier | -0.71 ns (77,572 um2) | +0.18 ns (92,420 um2) |
| `PIPE=2`: split multiplier | -0.30 ns (79,626 um2) | **+1.46 ns** (96,720 um2) |

Speed mapping did nothing for the original design. It took the design change and the mapping together.

## Run

    bash run.sh after_200MHz CLK_PERIOD=5 PIPE=2 MAP=speed     # final version
    bash run.sh before_200MHz CLK_PERIOD=5 PIPE=0 MAP=area     # starting point

`run.sh` simulates the RTL, synthesises, places, builds the clock tree, routes, extracts, runs sign-off timing,
writes GDSII, runs DRC and LVS, simulates the routed netlist and prints a summary.

## Tools

Yosys, OpenROAD (with OpenSTA and OpenRCX), KLayout and Icarus Verilog. Process files and the KLayout DRC and LVS
decks come from [OpenROAD-flow-scripts](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts), and
`flow/abc_speed.script` is copied from it. `run.sh` expects them in `~/pd`: `sky130hd/` and `util/` from that
repository, `openroad/` (release build), a `ys` environment with Yosys and Icarus, and Python with `klayout`.

## Results folder

`results/after_200MHz` and `results/before_200MHz` hold the reports and the routed netlist; start with `summary.txt`.
The finished layout is `results/after_200MHz/final.gds.gz`, which KLayout opens directly. The routing, antenna and
slew/capacitance violation reports were empty, meaning no violations, so they are not included. The DEF, SPEF and LVS database are
left out for size; `run.sh` creates them again.

The GDSII contains standard cells from the SkyWater SKY130 process design kit (Apache License 2.0).

## Limits

- Typical corner only (25 C, 1.8 V). No slow or fast corner and no on-chip variation.
- The KLayout DRC deck runs its metal-layer and grid checks; its transistor-layer group is off by default.
- Gate-level simulation has no wire delays; timing is checked by STA.
- Not manufactured.
