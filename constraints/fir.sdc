# 200 MHz target
create_clock -name clk -period 5.000 [get_ports {clk}]
derive_clock_uncertainty

# rst_n is asynchronous. The synchroniser is added with the top level.
set_false_path -from [get_ports {rst_n}]
