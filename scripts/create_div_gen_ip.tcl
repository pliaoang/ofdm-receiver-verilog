# create_div_gen_ip.tcl
# Re-create the Xilinx Divider Generator IP (div_gen_0) used by
# rtl/channel_est_eq.v. The original .xci was not kept, so this configuration
# is reconstructed from the port widths and bit slicing in channel_est_eq.v:
#   unsigned 60-bit dividend / 44-bit divisor, integer quotient + remainder,
#   1-bit dividend TUSER (sign of the numerator), non-blocking AXI-Stream.
#
# Usage inside an open Vivado project (Tcl console):
#   source scripts/create_div_gen_ip.tcl
# or stand-alone (creates the IP under ./ip):
#   vivado -mode batch -source scripts/create_div_gen_ip.tcl

set part xc7a200tfbg484-1

if {[catch {current_project}]} {
    create_project -in_memory -part $part
    set ip_dir [file normalize ./ip]
    file mkdir $ip_dir
    set ip_args [list -dir $ip_dir]
} else {
    set ip_args {}
}

create_ip -name div_gen -vendor xilinx.com -library ip -module_name div_gen_0 {*}$ip_args

set_property -dict [list \
    CONFIG.algorithm_type              {Radix2} \
    CONFIG.dividend_and_quotient_width {60} \
    CONFIG.divisor_width               {44} \
    CONFIG.operand_sign                {Unsigned} \
    CONFIG.remainder_type              {Remainder} \
    CONFIG.fractional_width            {44} \
    CONFIG.clocks_per_division         {1} \
    CONFIG.dividend_has_tuser          {true} \
    CONFIG.dividend_tuser_width        {1} \
    CONFIG.FlowControl                 {NonBlocking} \
    CONFIG.latency_configuration       {Automatic} \
] [get_ips div_gen_0]

generate_target {instantiation_template synthesis simulation} [get_ips div_gen_0]
puts "div_gen_0 generated: [get_property IP_FILE [get_ips div_gen_0]]"
foreach p {dividend_and_quotient_width divisor_width remainder_type latency} {
    puts "  $p = [get_property CONFIG.$p [get_ips div_gen_0]]"
}
