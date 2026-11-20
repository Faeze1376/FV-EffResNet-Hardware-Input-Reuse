set root [file normalize [file join [file dirname [info script]] ..]]
set_param general.maxThreads 2
create_project fp_units $root/build/fp_units -part xc7z020clg400-1 -force
source $root/scripts/create_floating_ips.tcl
set files [list $root/rtl/numeric_contract.vhd $root/rtl/network_arithmetic.vhd $root/rtl/floating_alu.vhd]
add_files $files
set_property file_type {VHDL 2008} [get_files $files]
set config $root/build/fp_units/floating_test_configuration.vhd
set stream [open $config w]
puts $stream "package floating_test_configuration is constant VECTOR_PATH : string := \"$root/tb/data/\"; end package;"
close $stream
add_files -fileset sim_1 [list $config $root/tb/tb_floating_alu.vhd]
set_property file_type {VHDL 2008} [get_files tb_floating_alu.vhd]
set_property top tb_floating_alu [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property xsim.elaborate.debug_level off [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
close_sim
close_project
exit
