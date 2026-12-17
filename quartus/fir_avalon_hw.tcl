# Platform Designer component description for fir_avalon.
package require -exact qsys 16.0

set_module_property NAME fir_avalon
set_module_property VERSION 1.0
set_module_property DISPLAY_NAME "FIR filter (Avalon-ST, Avalon-MM)"
set_module_property GROUP "DSP"
set_module_property EDITABLE false

# RTL files
add_fileset QUARTUS_SYNTH QUARTUS_SYNTH "" ""
set_fileset_property QUARTUS_SYNTH TOP_LEVEL fir_avalon
foreach name {reset_sync skid_buffer avmm_regs fir_core fir_avalon} {
    add_fileset_file $name.sv SYSTEM_VERILOG PATH ../rtl/$name.sv
}

# Parameters
proc add_int_parameter {name value low high} {
    add_parameter $name INTEGER $value
    set_parameter_property $name DISPLAY_NAME $name
    set_parameter_property $name ALLOWED_RANGES $low:$high
    set_parameter_property $name HDL_PARAMETER true
}
add_int_parameter N_TAPS    32 2 192
add_int_parameter DATA_W    16 8 24
add_int_parameter COEF_W    16 8 18
add_int_parameter OUT_SHIFT 15 0 31
add_int_parameter ADDR_W    8  8 8

# Clock and reset
add_interface clock clock end
add_interface_port clock clk clk Input 1

add_interface reset reset end
# Asynchronous input: reset_sync inside the component handles the release.
set_interface_property reset synchronousEdges NONE
add_interface_port reset reset_n reset_n Input 1

# Avalon-MM slave: control, status and coefficients
add_interface csr avalon end
set_interface_property csr associatedClock clock
set_interface_property csr associatedReset reset
set_interface_property csr addressUnits WORDS
set_interface_property csr readLatency 1
set_interface_property csr readWaitTime 0
add_interface_port csr avs_address   address   Input  8
add_interface_port csr avs_read      read      Input  1
add_interface_port csr avs_readdata  readdata  Output 32
add_interface_port csr avs_write     write     Input  1
add_interface_port csr avs_writedata writedata Input  32

# Avalon-ST sink and source. Port widths follow DATA_W.
add_interface sink avalon_streaming end
set_interface_property sink associatedClock clock
set_interface_property sink associatedReset reset
set_interface_property sink readyLatency 0
add_interface_port sink asi_valid valid Input  1
add_interface_port sink asi_ready ready Output 1
add_interface_port sink asi_data  data  Input  16

add_interface source avalon_streaming start
set_interface_property source associatedClock clock
set_interface_property source associatedReset reset
set_interface_property source readyLatency 0
add_interface_port source aso_valid valid Output 1
add_interface_port source aso_ready ready Input  1
add_interface_port source aso_data  data  Output 16

set_module_property ELABORATION_CALLBACK elaborate
proc elaborate {} {
    set width [get_parameter_value DATA_W]
    set_port_property asi_data WIDTH_EXPR $width
    set_port_property aso_data WIDTH_EXPR $width
    set_interface_property sink   dataBitsPerSymbol $width
    set_interface_property source dataBitsPerSymbol $width
}
