# Functional RTL simulation with the installed vendor arithmetic C model.
# Cycle totals from this configuration are NOT hardware performance evidence.
set root [file normalize [file join [file dirname [info script]] ..]]
set limit 122
if {[info exists ::env(MANUAL_LAST_PC)]} {set limit $::env(MANUAL_LAST_PC)}
set label functional_$limit
set lanes 2
set reuse true
set capacity 39936
set data_path $root/data/mmcbnu/
if {[info exists ::env(MANUAL_LANES)]} {set lanes $::env(MANUAL_LANES)}
if {[info exists ::env(MANUAL_REUSE)]} {set reuse $::env(MANUAL_REUSE)}
if {[info exists ::env(MANUAL_CACHE_CODES)]} {set capacity $::env(MANUAL_CACHE_CODES)}
if {[info exists ::env(MANUAL_DATA_PATH)]} {set data_path $::env(MANUAL_DATA_PATH)}
if {[info exists ::env(MANUAL_LABEL)]} {set label $::env(MANUAL_LABEL)}
if {![info exists ::env(FV_FP_CMODEL_ROOT)]} {error "Set FV_FP_CMODEL_ROOT to your installed AMD floating-point C model directory"}
set_param general.maxThreads 2
create_project $label $root/build/$label -part xc7z020clg400-1 -force
set rtl_files [list $root/rtl/numeric_contract.vhd $root/rtl/network_arithmetic.vhd $root/rtl/network_program.vhd $root/tb/dpi/fast_floating_alu.vhd $root/rtl/mac_engine.vhd $root/rtl/retained_code_cache.vhd $root/rtl/network_weights.vhd $root/rtl/manual_network.vhd $root/rtl/axi_word_bridge.vhd $root/rtl/control_registers.vhd $root/rtl/manual_accelerator.vhd]
add_files $rtl_files
set_property file_type {VHDL 2008} [get_files $rtl_files]
set configuration $root/build/$label/network_test_configuration.vhd
set stream [open $configuration w]
puts $stream "package network_test_configuration is"
puts $stream "constant DATA_PATH : string := \"$data_path\";"
puts $stream "constant TEST_LAST_PC : natural := $limit;"
puts $stream "constant TEST_LANES : positive := $lanes;"
puts $stream "constant TEST_REUSE : boolean := $reuse;"
puts $stream "constant TEST_CACHE_CODES : positive := $capacity;"
puts $stream "constant STALL_PERIOD : positive := 7;"
puts $stream "end package;"
close $stream
add_files -fileset sim_1 [list $configuration $root/tb/tb_manual_network.vhd $root/tb/dpi/vendor_fp_evaluator.sv]
set_property file_type {VHDL 2008} [get_files tb_manual_network.vhd]
set_property top manual_accelerator [get_filesets sources_1]
set_property top tb_manual_network [get_filesets sim_1]
set_property -dict [list xsim.elaborate.xelab.more_options "--sv_root $root/build/dpi/xsim.dir/work/xsc --sv_lib dpi"] [get_filesets sim_1]
set_property xsim.elaborate.debug_level off [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
close_sim
close_project
exit
