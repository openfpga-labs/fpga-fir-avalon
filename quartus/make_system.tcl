# Rebuild fir_system.qsys from scratch:
#   qsys-script --script=make_system.tcl --search-path=.,$
package require -exact qsys 16.0
create_system fir_system
set_project_property DEVICE_FAMILY "Cyclone V"
set_project_property DEVICE 5CSEMA5F31C6

add_instance clk_0 altera_clock_bridge
set_instance_parameter_value clk_0 EXPLICIT_CLOCK_RATE 200000000
add_instance rst_0 altera_reset_bridge
set_instance_parameter_value rst_0 ACTIVE_LOW_RESET 1
add_instance fir_0 fir_avalon

add_connection clk_0.out_clk rst_0.clk
add_connection clk_0.out_clk fir_0.clock
add_connection rst_0.out_reset fir_0.reset

foreach {name target} {clk clk_0.in_clk reset rst_0.in_reset csr fir_0.csr sink fir_0.sink source fir_0.source} {
    add_interface $name conduit end
    set_interface_property $name EXPORT_OF $target
}
save_system fir_system.qsys
