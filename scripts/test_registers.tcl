set root [file normalize [file join [file dirname [info script]] ..]]
create_project register_test $root/build/register_test -part xc7z020clg400-1 -force
add_files $root/rtl/control_registers.vhd
add_files -fileset sim_1 $root/tb/tb_registers.vhd
set_property file_type {VHDL 2008} [get_files *.vhd]
set_property top tb_registers [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation
close_sim
exit


