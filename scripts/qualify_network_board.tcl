# Independently qualify the routed design. Missing evidence is a failure.
set root [file normalize [file join [file dirname [info script]] ..]]
set output $root/reports/board
set_param general.maxThreads 2
open_checkpoint $output/routed.dcp
set issues {}
set metrics [dict create scope {Post-route PL timing; no physical board measurement}]
report_methodology -file $output/methodology.rpt
set timing [report_timing_summary -report_unconstrained -max_paths 20 -return_string]
set stream [open $output/timing_qualified.rpt w]; puts $stream $timing; close $stream
report_pulse_width -file $output/pulse_width.rpt
report_clocks -file $output/clocks.rpt
report_route_status -file $output/route_status.rpt
report_utilization -hierarchical -file $output/utilization_hierarchical.rpt
report_drc -name board_drc -file $output/drc_qualified.rpt

set full_route [report_route_status -boolean_check ROUTED_FULLY]
set route_errors [report_route_status -boolean_check ERRORS_IN_ROUTES]
dict set metrics routed_fully $full_route
dict set metrics errors_in_routes $route_errors
if {!$full_route || $route_errors} {lappend issues {Incomplete or erroneous routing}}

# This is the documented Vivado 2022.2 summary layout: three groups of
# slack, total negative slack, failing endpoints and checked endpoints.
set summary {}
set in_summary 0
foreach line [split $timing "\n"] {
  if {[string first {WNS(ns)} $line]>=0 && [string first {WPWS(ns)} $line]>=0} {set in_summary 1; continue}
  if {$in_summary} {
    set fields [regexp -all -inline {\S+} $line]
    if {[llength $fields]==12 && [string is double -strict [lindex $fields 0]]} {
      set summary $fields; break
    }
  }
}
if {[llength $summary]!=12} {
  lappend issues {Timing summary missing or unrecognized}
} else {
  foreach {kind offset} {setup 0 hold 4 pulse_width 8} {
    set slack [lindex $summary $offset]
    set failures [lindex $summary [expr {$offset+2}]]
    set endpoints [lindex $summary [expr {$offset+3}]]
    dict set metrics ${kind}_slack_ns $slack
    dict set metrics ${kind}_failing_endpoints $failures
    dict set metrics ${kind}_checked_endpoints $endpoints
    if {![string is double -strict $slack] || ![string is integer -strict $failures] ||
        ![string is integer -strict $endpoints]} {lappend issues "Invalid $kind metrics"; continue}
    if {$slack<0 || $failures!=0 || $endpoints<=0} {lappend issues "$kind timing not satisfied"}
  }
}

set checks {no_clock constant_clock pulse_width_clock unconstrained_internal_endpoints no_input_delay no_output_delay multiple_clock generated_clocks loops partial_input_delay partial_output_delay latch_loops}
set coverage [check_timing -override_defaults $checks -verbose -return_string]
set stream [open $output/timing_coverage.rpt w]; puts $stream $coverage; close $stream
foreach check $checks {
  set pattern [format {checking %s \(([0-9]+)\)} $check]
  if {![regexp $pattern $coverage -> count]} {
    lappend issues "Missing timing coverage check: $check"
  } else {
    dict set metrics coverage_$check $count
    if {$count!=0} {lappend issues "$check has $count findings"}
  }
}

set clock_pins [get_pins -hier -quiet -filter {NAME =~ */accelerator/inst/ap_clk || NAME =~ */core/ap_clk}]
set core_clocks [get_clocks -quiet -of_objects $clock_pins]
set periods {}
foreach clock $core_clocks {lappend periods [get_property PERIOD $clock]}
set periods [lsort -unique $periods]
dict set metrics core_clock_periods_ns [join $periods ,]
if {[llength $periods]!=1 || abs([lindex $periods 0]-25.0)>0.001} {
  lappend issues {Core 40 MHz clock not uniquely established}
}
set severe 0
foreach violation [get_drc_violations -quiet -name board_drc] {
  set severity [get_property SEVERITY $violation]
  if {$severity eq "Error" || $severity eq "Critical Warning"} {incr severe}
}
dict set metrics severe_drc_violations $severe
if {$severe>0} {lappend issues {Severe design-rule violations present}}
dict set metrics status [expr {[llength $issues]==0 ? "passed" : "failed"}]
dict set metrics issues [join $issues {; }]
set stream [open $output/qualification.tsv w]
dict for {key value} $metrics {puts $stream "$key\t$value"}
close $stream
puts "MANUAL_BOARD_QUALIFICATION [dict get $metrics status]: [join $issues {; }]"
close_design
if {[llength $issues]>0} {exit 1}
exit
