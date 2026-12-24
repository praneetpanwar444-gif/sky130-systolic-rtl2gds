#!/usr/bin/env bash
# RTL to GDS in one command. Results go to ~/pd/work/<name> and are copied back to results/<name>.
#   ./run.sh <name> [CLK_PERIOD=10] [PIPE=0] [UTIL=40] [DENSITY=0.6] [MAP=area|speed]
set -euo pipefail
NAME=${1:?give the run a name}; shift || true
export CLK_PERIOD=10 PIPE=0 UTIL=40 DENSITY=0.60 SYNTH_OPTS= MAP=area SETUP_MARGIN=0 HOLD_MARGIN=0.05 THREADS=14
for kv in "$@"; do export "$kv"; done
SRC=$(cd "$(dirname "$0")" && pwd)
PD=${PD:-$HOME/pd}
export PLATFORM=$PD/sky130hd MAMBA_ROOT_PREFIX=$PD/mm
W=$PD/work/$NAME; rm -rf "$W"; mkdir -p "$W/build/reports"; cd "$W"
cp -r "$SRC/rtl" "$SRC/tb" "$SRC/flow" "$SRC/constraints" .
sed -i "s/W = 8, ACC = 20, PIPE = 0/W = 8, ACC = 20, PIPE = $PIPE/" rtl/*.v   # choose the PE version
ys() { "$PD/bin/micromamba" run -n ys "$@" 2> >(grep -v -E "libmamba|other mamba" >&2); }
PY=$PD/mmpy/envs/py/bin/python
export LIB=$PD/work/sky130_tt.lib
[ -s "$LIB" ] || $PY flow/mark_dont_use.py "$PLATFORM/lib/sky130_fd_sc_hd__tt_025C_1v80.lib" "$LIB"
step() { echo "== $(date +%T) $*"; }

step "1. RTL simulation"
ys iverilog -g2005-sv -DPIPE=$PIPE -o build/rtl.vvp tb/tb_systolic.v rtl/pe.v rtl/systolic_top.v
ys vvp build/rtl.vvp | tee build/reports/sim_rtl.txt; grep -q ^PASS build/reports/sim_rtl.txt

step "2. synthesis"
ABC_ARGS=; if [ $MAP = speed ]; then ABC_ARGS='-script flow/abc_speed.script'; fi
printf 'set_driving_cell sky130_fd_sc_hd__buf_2\nset_load 10\n' > build/abc.constr
sed -e "s#@LIB@#$LIB#g; s#@SYNTH_OPTS@#$SYNTH_OPTS#; s#@SPLIT@##; s#@ABC_ARGS@#$ABC_ARGS#" \
    -e "s#@PERIOD_PS@#$($PY -c "print(int($CLK_PERIOD*1000))")#" flow/synth.ys.in > build/synth.ys
ys yosys -q -l build/synth.log build/synth.ys > /dev/null
cp build/synth_stat.txt build/reports/; grep -E "Number of cells|Chip area" build/synth_stat.txt

step "3. floorplan, placement, clock tree, routing, extraction, timing"
export LD_LIBRARY_PATH=$PD/openroad/xlib QT_QPA_PLATFORM=offscreen
OR="$PD/openroad/bin/openroad -exit"
$OR flow/pnr.tcl > build/pnr.log 2>&1 || { tail -30 build/pnr.log; exit 1; }
$OR flow/signoff.tcl > build/signoff.log 2>&1 || { tail -30 build/signoff.log; exit 1; }
unset LD_LIBRARY_PATH
cat build/pnr.log build/signoff.log > build/all.log
grep -E "^SNAP" build/all.log | tee build/reports/timing_by_stage.txt

step "4. GDS, DRC and LVS (KLayout), gate-level simulation"
$PY $PD/util/generate_klayout_tech.py --template $PLATFORM/sky130hd.lyt --output build/sky130hd.lyt \
    --lef-files $PLATFORM/lef/sky130_fd_sc_hd.tlef $PLATFORM/lef/sky130_fd_sc_hd_merged.lef
$PY $PD/util/def2stream.py --design-name systolic_top --in-def build/final.def --out-file build/final.gds \
    --in-files "$PLATFORM/gds/sky130_fd_sc_hd.gds" --tech-file build/sky130hd.lyt > build/gds.log 2>&1 || { tail build/gds.log; exit 1; }
cat $PLATFORM/cdl/sky130hd.cdl build/final.cdl > build/lvs.cdl     # cell transistors + our netlist
( $PY $PD/util/klayout_drc.py --deck $PLATFORM/drc/sky130hd_drc.py --in-gds build/final.gds --report-file build/reports/drc.lyrdb > build/drc.log 2>&1; echo "drc exit $?" >> build/drc.log ) &
( $PY $PD/util/klayout_lvs.py --deck $PLATFORM/lvs/sky130hd_lvs.py --in-gds build/final.gds --cdl-file build/lvs.cdl --top-cell systolic_top --report-file build/reports/lvs.lvsdb > build/lvs.log 2>&1; echo "lvs exit $?" >> build/lvs.log ) &
( ys yosys -q -p "read_liberty -ignore_miss_func -ignore_miss_dir $LIB; write_verilog build/cells.v" > build/cells.log 2>&1
  ys iverilog -g2005-sv -DGATE -DTESTS=300 -o build/gate.vvp tb/tb_systolic.v build/final.v build/cells.v && ys vvp build/gate.vvp > build/reports/sim_gate.txt ) &
wait
cat build/reports/sim_gate.txt; tail -n 2 build/drc.log build/lvs.log
$PY flow/picture.py build/final.gds build/reports/layout
$PY flow/summary.py build | tee build/reports/summary.txt

mkdir -p "$SRC/results/$NAME"; cp build/reports/* "$SRC/results/$NAME/"
cp build/final.gds build/final.def build/final.v build/final.spef "$SRC/results/$NAME/"
step done
