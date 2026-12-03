# run_xsim.tcl
# Behavioral simulation of the frame-level testbench in Vivado XSim with the
# real Xilinx divider IP (instead of sim/div_gen_0_model.v).
#
# Usage (from the repository root):
#   vivado -mode batch -source scripts/run_xsim.tcl -tclargs <MOD_SCHEME> <SNR_DB> [<SNR_DB> ...]
#   e.g. vivado -mode batch -source scripts/run_xsim.tcl -tclargs 1 0 15
# MOD_SCHEME: 0 = QPSK, 1 = 16-QAM. Results are printed from simulate.log.

set repo     [file normalize [file dirname [info script]]/..]
set mod      [lindex $argv 0]
set snr_list [lrange $argv 1 end]
if {$mod eq ""} { set mod 0 }
if {[llength $snr_list] == 0} { set snr_list {15} }

set proj_dir $repo/build/vivado_sim
file delete -force $proj_dir
create_project ofdm_rx_sim $proj_dir -part xc7a200tfbg484-1

add_files -norecurse [glob $repo/rtl/*.v]
add_files -fileset sim_1 -norecurse $repo/tb/tb_ofdm_rx_ctrl_frame.v
set_property top tb_ofdm_rx_ctrl_frame [get_filesets sim_1]

source $repo/scripts/create_div_gen_ip.tcl

set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.xsim.more_options} \
    -value "-testplusarg VEC_DIR=$repo/vectors" -objects [get_filesets sim_1]

set sim_dir $proj_dir/ofdm_rx_sim.sim/sim_1/behav/xsim

foreach snr $snr_list {
    set_property generic "MOD_SCHEME=$mod SNR_DB=$snr" [get_filesets sim_1]
    launch_simulation -simset sim_1 -mode behavioral
    close_sim -force
    set log $sim_dir/simulate.log
    set fh [open $log r]
    foreach line [split [read $fh] "\n"] {
        if {[string match "RESULT*" $line]} { puts "XSIM $line" }
    }
    close $fh
}
