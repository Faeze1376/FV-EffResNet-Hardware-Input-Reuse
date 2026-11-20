set root [file normalize [file join [file dirname [info script]] ..]]
create_project manual_kernels $root/vivado/manual_kernels -part xc7z020clg400-1 -force
set_property target_language VHDL [current_project]
add_files [list $root/rtl/numeric_contract.vhd $root/rtl/input_quantizer.vhd $root/rtl/mac_engine.vhd $root/rtl/retained_code_cache.vhd]
add_files -fileset sim_1 [list $root/tb/tb_manual_numeric.vhd $root/tb/tb_retained_code_cache.vhd]
set_property file_type {VHDL 2008} [get_files *.vhd]
set_property top input_quantizer [get_filesets sources_1]
set_property top tb_manual_numeric [get_filesets sim_1]
set_property generic "VECTOR_PATH=$root/tb/data/" [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
close_project
exit
