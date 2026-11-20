# Rebuild the bit-exact first packed design on PYNQ-Z2 at 40 MHz.
set root [file normalize [file join [file dirname [info script]] ..]]
set_param general.maxThreads 2
set_param board.repoPaths [list $root/board_files]
create_project manual_board $root/build/manual_board -part xc7z020clg400-1 -force
set_property target_language VHDL [current_project]
set_property board_part tul.com.tw:pynq-z2:part0:1.0 [current_project]
source $root/scripts/create_floating_ips.tcl
set files [glob -directory $root/rtl *.vhd]
add_files $files
set_property file_type {VHDL 2008} [get_files $files]
# IP Integrator 2022.2 accepts a VHDL-93 module-reference boundary; the
# implementation units below this wrapper remain VHDL-2008.
set_property file_type VHDL [get_files $root/rtl/manual_accelerator_bd.vhd]
update_compile_order -fileset sources_1
create_bd_design system
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 -config {make_external "FIXED_IO, DDR" apply_board_preset "1" Master "Disable" Slave "Disable"} [get_bd_cells ps7]
set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 {1} CONFIG.PCW_USE_S_AXI_HP0 {1} CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {40}] [get_bd_cells ps7]
create_bd_cell -type module -reference manual_accelerator_bd accelerator
set_property CONFIG.WEIGHT_FILE $root/data/mmcbnu/weights_packed.mem [get_bd_cells accelerator]
set_property CONFIG.ENABLE_REUSE true [get_bd_cells accelerator]
set_property CONFIG.ASSOCIATED_BUSIF {m_axi_memory:s_axi_control} [get_bd_pins accelerator/ap_clk]
set_property CONFIG.ASSOCIATED_RESET ap_rst_n [get_bd_pins accelerator/ap_clk]
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] [get_bd_pins accelerator/ap_clk]
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config {Master "/ps7/M_AXI_GP0" Slave "/accelerator/s_axi_control" Clk_master "Auto" Clk_slave "Auto" Clk_xbar "Auto" intc_ip "New AXI Interconnect"} [get_bd_intf_pins accelerator/s_axi_control]
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config {Master "/accelerator/m_axi_memory" Slave "/ps7/S_AXI_HP0" Clk_master "Auto" Clk_slave "Auto" Clk_xbar "Auto" intc_ip "New AXI Interconnect"} [get_bd_intf_pins ps7/S_AXI_HP0]
if {[llength [get_bd_nets -quiet -of_objects [get_bd_pins accelerator/ap_rst_n]]]==0} {
  set reset_cells [get_bd_cells -hier -filter {VLNV =~ xilinx.com:ip:proc_sys_reset:*}]
  if {[llength $reset_cells]!=1} {error "Expected one synchronized reset controller"}
  connect_bd_net [get_bd_pins [lindex $reset_cells 0]/peripheral_aresetn] [get_bd_pins accelerator/ap_rst_n]
}
assign_bd_address
validate_bd_design
save_bd_design
generate_target all [get_files system.bd]
add_files -norecurse [make_wrapper -files [get_files system.bd] -top]
set_property top system_wrapper [get_filesets sources_1]
update_compile_order -fileset sources_1
launch_runs synth_1 -jobs 2
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Manual board synthesis failed"}
launch_runs impl_1 -to_step route_design -jobs 2
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Manual board routing failed"}
open_run impl_1
file mkdir $root/reports/board
report_timing_summary -max_paths 10 -file $root/reports/board/timing.rpt
report_utilization -file $root/reports/board/utilization.rpt
report_drc -file $root/reports/board/drc.rpt
write_checkpoint -force $root/reports/board/routed.dcp
set setup_paths [get_timing_paths -delay_type max -max_paths 1]
set hold_paths [get_timing_paths -delay_type min -max_paths 1]
if {[llength $setup_paths]==0 || [llength $hold_paths]==0} {error "Timing coverage is missing"}
if {[get_property SLACK [lindex $setup_paths 0]]<0 || [get_property SLACK [lindex $hold_paths 0]]<0} {
  error "Manual board timing failed; bitstream withheld"
}
close_design
launch_runs impl_1 -to_step write_bitstream -jobs 2
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Manual bitstream generation failed"}
file copy -force $root/build/manual_board/manual_board.runs/impl_1/system_wrapper.bit $root/data/mmcbnu/manual_accelerator.bit
file copy -force $root/build/manual_board/manual_board.gen/sources_1/bd/system/hw_handoff/system.hwh $root/data/mmcbnu/manual_accelerator.hwh
close_project
exit
