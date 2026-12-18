# 200 MHz target
create_clock -name clk -period 5.000 [get_ports {clk}]
derive_clock_uncertainty

# reset_n is asynchronous and goes through reset_sync.
set_false_path -from [get_ports {reset_n}]
