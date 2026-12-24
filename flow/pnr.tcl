# Steps 2 to 6: gates to routed layout (OpenROAD, SKY130 HD)
set P $::env(PLATFORM); set B build
file mkdir $B/reports
proc snap {stage} {                       ;# timing summary after each step
    puts "SNAP $stage wns_setup=[format %.3f [worst_slack -max]] wns_hold=[format %.3f [worst_slack -min]] tns=[format %.3f [total_negative_slack]]"
}

# ---- 2. read the design ----
read_lef $P/lef/sky130_fd_sc_hd.tlef
read_lef $P/lef/sky130_fd_sc_hd_merged.lef
read_liberty $::env(LIB)
read_verilog $B/netlist.v
link_design systolic_top
read_sdc constraints/systolic.sdc
foreach c {sky130_fd_sc_hd__probe* sky130_fd_sc_hd__lpflow*} { catch { set_dont_use $c } }
source $P/setRC.tcl
snap synth_zero_wire

# ---- 3. floorplan: die size, rows, tracks, pins, taps, power grid ----
initialize_floorplan -site unithd -utilization $::env(UTIL) -aspect_ratio 1.0 -core_space 10
source $P/make_tracks.tcl
remove_buffers
tapcell -distance 14 -tapcell_master sky130_fd_sc_hd__tapvpwrvgnd_1
source $P/global_connect.tcl
source $P/pdn.tcl
pdngen
write_db $B/1_floorplan.odb

# ---- 4. placement ----
set_routing_layers -signal met1-met5 -clock met3-met5
set_global_routing_layer_adjustment met1-met5 0.3
place_pins -hor_layers met3 -ver_layers met2
global_placement -density $::env(DENSITY) -routability_driven -timing_driven
estimate_parasitics -placement
buffer_ports
repair_design
repair_tie_fanout -separation 0 sky130_fd_sc_hd__conb_1/HI
repair_tie_fanout -separation 0 sky130_fd_sc_hd__conb_1/LO
set_placement_padding -global -left 0 -right 0
detailed_placement
optimize_mirroring
check_placement -verbose
estimate_parasitics -placement
snap placed
write_db $B/2_placed.odb

# ---- 5. clock tree ----
repair_clock_inverters
clock_tree_synthesis -root_buf sky130_fd_sc_hd__clkbuf_16 -buf_list "sky130_fd_sc_hd__clkbuf_4 sky130_fd_sc_hd__clkbuf_8 sky130_fd_sc_hd__clkbuf_16" -sink_clustering_enable -sink_clustering_size 25 -sink_clustering_max_diameter 60
set_propagated_clock [all_clocks]
detailed_placement
estimate_parasitics -placement
snap cts_before_repair
repair_timing -setup -setup_margin $::env(SETUP_MARGIN)
repair_timing -hold  -hold_margin  $::env(HOLD_MARGIN)
detailed_placement
check_placement -verbose
estimate_parasitics -placement
snap cts
report_clock_skew > $B/reports/clock_skew.rpt
write_db $B/3_cts.odb

# ---- 6. routing ----
pin_access
global_route -guide_file $B/route.guide -congestion_iterations 50 -verbose
repair_antennas sky130_fd_sc_hd__diode_2
check_placement -verbose
estimate_parasitics -global_routing
snap global_route
set_thread_count $::env(THREADS)
detailed_route -output_drc $B/reports/route_drc.rpt -output_maze $B/maze.log \
    -droute_end_iter 64 -verbose 1
repair_antennas sky130_fd_sc_hd__diode_2 -iterations 5     ;# adds diodes and reroutes the nets it touched
check_placement -verbose
# Fillers go in last: antenna repair needs free sites for its diodes.
filler_placement "sky130_fd_sc_hd__fill_1 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_8"
global_connect
write_db $B/4_routed.odb
write_sdc -no_timestamp $B/routed.sdc
puts "ROUTE_DONE"
exit
