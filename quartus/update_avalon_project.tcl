# Run once in the Quartus Tcl Console with the fir_avalon project open:
#   source update_avalon_project.tcl
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/avmm_regs.sv

# Coefficients are now loaded through registers, so there is no coef port.
set_instance_assignment -name VIRTUAL_PIN -remove -to {coef[*][*]}

foreach port {{avs_address[*]} avs_read {avs_readdata[*]} avs_write {avs_writedata[*]}} {
    set_instance_assignment -name VIRTUAL_PIN ON -to $port
}
export_assignments
