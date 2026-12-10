#!/bin/bash
# Standalone Yosys synthesis sanity check (not the signoff netlist; LibreLane runs its own).
set -e
LIB=${PDK_ROOT:-../IHP-Open-PDK}/ihp-sg13g2/libs.ref/sg13g2_stdcell/lib/sg13g2_stdcell_typ_1p20V_25C.lib
yosys -q -p "read_verilog rtl/uart_core.v; synth -top uart_core -flatten; dfflibmap -liberty $LIB; abc -liberty $LIB; opt_clean; stat -liberty $LIB"
