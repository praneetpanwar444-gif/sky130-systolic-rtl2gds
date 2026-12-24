# Clock period comes from the run script so the same file serves every experiment.
create_clock -name clk -period $::env(CLK_PERIOD) [get_ports clk]
set_clock_uncertainty -setup 0.25 [get_clocks clk]
set_clock_uncertainty -hold  0.10 [get_clocks clk]
set_clock_transition 0.15 [get_clocks clk]

# The block outside is assumed to use 20 % of the cycle on each side.
set io_delay [expr 0.2 * $::env(CLK_PERIOD)]
set data_in  [list]
foreach p [all_inputs] { if {[get_property $p full_name] != "clk"} { lappend data_in $p } }
set_input_delay  $io_delay -clock clk $data_in
set_output_delay $io_delay -clock clk [all_outputs]
set_driving_cell -lib_cell sky130_fd_sc_hd__buf_2 $data_in
set_load 0.033 [all_outputs]
set_false_path -from [get_ports rst_n]
