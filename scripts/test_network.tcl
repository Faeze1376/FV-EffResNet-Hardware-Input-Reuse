set root [file normalize [file join [file dirname [info script]] ..]]
set limit 122
if {[info exists ::env(MANUAL_LAST_PC)]} {set limit $::env(MANUAL_LAST_PC)}
set first 0
if {[info exists ::env(MANUAL_FIRST_PC)]} {set first $::env(MANUAL_FIRST_PC)}
if {$first>$limit} {error "MANUAL_FIRST_PC must not exceed MANUAL_LAST_PC"}
set label full
if {$first!=0} {set label isolated}
if {$limit!=122 && $first==0} {set label smoke}
set_param general.maxThreads 2
create_project manual_network_$label $root/build/network_$label -part xc7z020clg400-1 -force
set_property target_language VHDL [current_project]
source $root/scripts/create_floating_ips.tcl
set rtl_files [list $root/rtl/numeric_contract.vhd $root/rtl/network_arithmetic.vhd $root/rtl/network_program.vhd $root/rtl/floating_alu.vhd $root/rtl/input_quantizer.vhd $root/rtl/mac_engine.vhd $root/rtl/retained_code_cache.vhd $root/rtl/network_weights.vhd $root/rtl/manual_network.vhd]
add_files $rtl_files
set_property file_type {VHDL 2008} [get_files $rtl_files]
set configuration $root/build/network_$label/network_test_configuration.vhd
set stream [open $configuration w]
puts $stream "package network_test_configuration is"
set data_path $root/data/mmcbnu/
if {[info exists ::env(MANUAL_DATA_PATH)]} {set data_path $::env(MANUAL_DATA_PATH)}
puts $stream "constant DATA_PATH : string := \"$data_path\";"
puts $stream "constant TEST_FIRST_PC : natural := $first;"
puts $stream "constant TEST_LAST_PC : natural := $limit;"
puts $stream "constant TEST_LANES : positive := 2;"
puts $stream "constant TEST_REUSE : boolean := true;"
puts $stream "constant TEST_CACHE_CODES : positive := 39936;"
puts $stream "constant STALL_PERIOD : positive := 7;"
puts $stream "end package;"
close $stream
add_files -fileset sim_1 $configuration
add_files -fileset sim_1 $root/tb/tb_manual_network.vhd
set_property file_type {VHDL 2008} [get_files tb_manual_network.vhd]
set_property top manual_network [get_filesets sources_1]
set_property top tb_manual_network [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property xsim.elaborate.debug_level off [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
close_sim
close_project
exit
