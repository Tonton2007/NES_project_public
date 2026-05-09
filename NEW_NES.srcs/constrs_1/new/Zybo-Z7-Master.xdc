## Zybo Z7-20 constraints for nes_top.sv
##
## Notes:
## - DDR3 and FIXED_IO pins are NOT listed here. The Zynq PS handles those
##   automatically when "ZYNQ7 Processing System" board automation is run
##   in the block design.
## - USB-OTG pins are also handled by the PS (they're MIO pins, not PL pins).

##------------------------------------------------------------------------------
## Clock signal - 125 MHz onboard oscillator
##------------------------------------------------------------------------------
## Zybo Z7-20 constraints for nes_top.sv
##
## DDR3, FIXED_IO, and USB-OTG pins are handled by the Zynq PS block design.
## They do not need to be listed here.
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets nes_core/dma/sel0[0]]
##------------------------------------------------------------------------------
## Clock signal - 125 MHz onboard oscillator
##------------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN K17 IOSTANDARD LVCMOS33 } [get_ports { sysclk }]
create_clock -name sys_clk_pin -period 8.000 [get_ports { sysclk }]

##------------------------------------------------------------------------------
## LEDs
##------------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN M14 IOSTANDARD LVCMOS33 } [get_ports { led[0] }]
set_property -dict { PACKAGE_PIN M15 IOSTANDARD LVCMOS33 } [get_ports { led[1] }]
set_property -dict { PACKAGE_PIN G14 IOSTANDARD LVCMOS33 } [get_ports { led[2] }]
set_property -dict { PACKAGE_PIN D18 IOSTANDARD LVCMOS33 } [get_ports { led[3] }]

##------------------------------------------------------------------------------
## HDMI TX
##------------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN E18 IOSTANDARD LVCMOS33 } [get_ports { hdmi_tx_hpd }]

set_property -dict { PACKAGE_PIN H16 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_clk_p }]
set_property -dict { PACKAGE_PIN H17 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_clk_n }]

set_property -dict { PACKAGE_PIN D19 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_p[0] }]
set_property -dict { PACKAGE_PIN D20 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_n[0] }]

set_property -dict { PACKAGE_PIN C20 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_p[1] }]
set_property -dict { PACKAGE_PIN B20 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_n[1] }]

set_property -dict { PACKAGE_PIN B19 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_p[2] }]
set_property -dict { PACKAGE_PIN A20 IOSTANDARD TMDS_33 } [get_ports { hdmi_tx_n[2] }]

##------------------------------------------------------------------------------
## Optional: false paths for unrelated NES/pixel framebuffer crossing
## Leave this commented out until the design builds successfully.
##------------------------------------------------------------------------------
# set_false_path -from [get_clocks clk_out3_clk_wiz_0] -to [get_clocks clk_out1_clk_wiz_0]
# set_false_path -from [get_clocks clk_out1_clk_wiz_0] -to [get_clocks clk_out3_clk_wiz_0]