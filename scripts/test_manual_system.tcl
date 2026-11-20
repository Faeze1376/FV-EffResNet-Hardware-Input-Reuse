# Full AXI-Lite + AXI4 memory integration test with real Vivado FP IP.
set root [file normalize [file join [file dirname [info script]] ..]]
set_param general.maxThreads 2
create_project manual_system $root/build/manual_system -part xc7z020clg400-1 -force
set_property target_language VHDL [current_project]
source $root/scripts/create_floating_ips.tcl
set rtl_files [list $root/rtl/numeric_contract.vhd $root/rtl/network_arithmetic.vhd \
  $root/rtl/network_program.vhd $root/rtl/floating_alu.vhd $root/rtl/input_quantizer.vhd \
  $root/rtl/mac_engine.vhd $root/rtl/retained_code_cache.vhd $root/rtl/network_weights.vhd \
  $root/rtl/manual_network.vhd $root/rtl/axi_word_bridge.vhd \
  $root/rtl/control_registers.vhd $root/rtl/manual_accelerator.vhd]
add_files $rtl_files
set_property file_type {VHDL 2008} [get_files $rtl_files]
set configuration $root/build/manual_system/network_test_configuration.vhd
set stream [open $configuration w]
puts $stream "package network_test_configuration is"
puts $stream "constant DATA_PATH : string := \"$root/data/mmcbnu/\";"
puts $stream "constant TEST_LANES : positive := 2;"
puts $stream "constant TEST_REUSE : boolean := true;"
puts $stream "constant TEST_CACHE_CODES : positive := 39936;"
puts $stream "end package;"
close $stream
add_files -fileset sim_1 [list $configuration $root/tb/tb_manual_system.vhd]
set_property file_type {VHDL 2008} [get_files tb_manual_system.vhd]
set_property top manual_accelerator [get_filesets sources_1]
set_property top tb_manual_system [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property xsim.elaborate.debug_level off [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
close_sim
close_project
exit
