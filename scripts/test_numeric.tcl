set root [file normalize [file join [file dirname [info script]] ..]]
cd $root
create_project manual_numeric $root/build/numeric -part xc7z020clg400-1 -force
add_files [list $root/rtl/numeric_contract.vhd $root/rtl/input_quantizer.vhd $root/rtl/mac_engine.vhd $root/rtl/retained_code_cache.vhd]
add_files -fileset sim_1 $root/tb/tb_manual_numeric.vhd
set_property file_type {VHDL 2008} [get_files *.vhd]
set_property top tb_manual_numeric [get_filesets sim_1]
set_property generic "VECTOR_PATH=$root/tb/data/" [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property xsim.elaborate.debug_level off [get_filesets sim_1]
launch_simulation
close_sim
close_project
exit
