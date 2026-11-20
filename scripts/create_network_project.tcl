set root [file normalize [file join [file dirname [info script]] ..]]
set_param general.maxThreads 2
create_project manual_accelerator $root/vivado/manual_accelerator -part xc7z020clg400-1 -force
set_property target_language VHDL [current_project]
source $root/scripts/create_floating_ips.tcl
set files [list $root/rtl/numeric_contract.vhd $root/rtl/network_arithmetic.vhd $root/rtl/network_program.vhd $root/rtl/floating_alu.vhd $root/rtl/input_quantizer.vhd $root/rtl/mac_engine.vhd $root/rtl/retained_code_cache.vhd $root/rtl/network_weights.vhd $root/rtl/manual_network.vhd $root/rtl/axi_word_bridge.vhd $root/rtl/control_registers.vhd $root/rtl/manual_accelerator.vhd]
add_files $files
set_property file_type {VHDL 2008} [get_files $files]
set_property top manual_accelerator [get_filesets sources_1]
set_property generic "LANES=2 ENABLE_REUSE=true WEIGHT_FILE=$root/data/mmcbnu/weights_packed.mem" [get_filesets sources_1]
update_compile_order -fileset sources_1
set constraints $root/vivado/manual_accelerator/core.xdc
set stream [open $constraints w]
puts $stream "create_clock -name core_clk -period 25 \[get_ports ap_clk\]"
close $stream
add_files -fileset constrs_1 $constraints
close_project
exit
