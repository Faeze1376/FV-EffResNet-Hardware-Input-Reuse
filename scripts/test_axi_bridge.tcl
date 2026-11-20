set root [file normalize [file join [file dirname [info script]] ..]]
create_project axi_bridge_test $root/build/axi_bridge_test -part xc7z020clg400-1 -force
add_files [list $root/rtl/numeric_contract.vhd $root/rtl/axi_word_bridge.vhd]
add_files -fileset sim_1 $root/tb/tb_axi_word_bridge.vhd
set_property file_type {VHDL 2008} [get_files *.vhd]
set_property top tb_axi_word_bridge [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation
close_sim
close_project
exit
