# Steps 7 and 8: extraction, sign-off timing, power, IR drop, final files
set P $::env(PLATFORM); set B build
proc snap {stage} {
    puts "SNAP $stage wns_setup=[format %.3f [worst_slack -max]] wns_hold=[format %.3f [worst_slack -min]] tns=[format %.3f [total_negative_slack]]"
}
read_liberty $::env(LIB)
read_db $B/4_routed.odb
read_sdc $B/routed.sdc
source $P/setRC.tcl
check_antennas -report_file $B/reports/antenna.rpt
if {![design_is_routed]} { error "unrouted nets" }

# ---- final files ----
set physical {sky130_fd_sc_hd__tapvpwrvgnd_1 sky130_fd_sc_hd__fill_1 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_8}
write_def $B/final.def
write_verilog -remove_cells $physical $B/final.v
write_cdl -include_fillers -masters $P/cdl/sky130hd.cdl $B/final.cdl

# ---- 7. parasitic extraction ----
define_process_corner -ext_model_index 0 X
set_extraction_rules_file $P/rcx_patterns.rules
extract_parasitics
write_spef $B/final.spef
read_spef $B/final.spef

# ---- 8. sign-off ----
snap signoff
report_checks -path_delay max -format full_clock_expanded -fields {slew cap input_pins nets fanout} -digits 3 > $B/reports/setup.rpt
report_checks -path_delay min -format full_clock_expanded -fields {slew cap input_pins nets fanout} -digits 3 > $B/reports/hold.rpt
report_check_types -max_slew -max_capacitance -max_fanout -violators > $B/reports/drv.rpt
report_clock_skew  > $B/reports/clock_skew.rpt
report_power       > $B/reports/power.rpt
puts "CELLUSAGE"; report_cell_usage
report_design_area
puts "CELLS [llength [get_cells *]]"
set_pdnsim_net_voltage -net VDD -voltage 1.8
analyze_power_grid -net VDD
puts "SIGNOFF_DONE"
exit
