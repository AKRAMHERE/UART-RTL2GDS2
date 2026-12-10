# RTL -> GDS flow for uart_core (IHP SG13G2, LibreLane)
PDK_ROOT ?= $(CURDIR)/../IHP-Open-PDK
PDK      ?= ihp-sg13g2
RUN_TAG  ?= $(shell ls librelane/runs 2>/dev/null | tail -n 1)

.PHONY: sim synth flow view drc clean
sim:                      ## RTL simulation (iverilog), prints "TB PASSED"
	iverilog -g2012 -Wall -o sim.vvp rtl/uart_core.v tb/tb_uart_core.v && vvp sim.vvp

synth:                    ## quick Yosys area estimate against the SG13G2 typical liberty
	scripts/quick_synth.sh

flow:                     ## full RTL -> GDS (synthesis, P&R, DRC, LVS, STA, antenna)
	librelane librelane/config.yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk --save-views-to final/

view:                     ## open the last run's GDS in KLayout
	klayout -l $(PDK_ROOT)/$(PDK)/libs.tech/klayout/tech/sg13g2.lyp final/gds/uart_core.gds

clean:
	rm -rf sim.vvp *.vcd librelane/runs final
