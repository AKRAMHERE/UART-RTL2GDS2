# uart_core: RTL to GDSII with an open-source toolchain (IHP SG13G2, 130 nm)

8N1 UART transmitter and receiver with a runtime baud divider, taken from Verilog to a DRC/LVS-checked GDS.

| Stage | Tool |
|---|---|
| RTL simulation (self-checking) | Icarus Verilog |
| Lint | Verilator |
| Synthesis | Yosys (via LibreLane) |
| Floorplan, placement, CTS, routing, STA, RCX, IR drop | OpenROAD / OpenSTA |
| GDS stream-out, XOR | Magic, KLayout |
| DRC | Magic; the KLayout deck is part of `make flow` but was not run in my sandbox |
| LVS | Netgen |

## Layout
- `rtl/uart_core.v`: design (see header comment for the interface)
- `tb/tb_uart_core.v`: self-checking testbench (loopback at several divisors, TX timing, +-3 % RX tolerance, framing error, break, glitch rejection, reset mid-frame)
- `librelane/config.yaml`: flow configuration (50 MHz target, 40 % core utilisation)
- `Makefile`: `make sim`, `make synth`, `make flow`, `make view`

## Run it
```
make sim      # expect: TB PASSED: 269 checks
make flow     # RTL -> GDS, results in final/ (gds/, lef/, spef/, sdf/, nl/, metrics.json)
make view
```
Versions that worked together: LibreLane 3.0.17 with IHP-Open-PDK commit
`c4b8b4e5e7a05f375cca3815d51b3a37721fbf5c` (the commit LibreLane 3.0.17 pins) and OpenROAD `dcf36133` (its pinned build).
The easiest way to get all tools matched is LibreLane's Nix shell or the IIC-OSIC-TOOLS container.
A newer PDK needs LibreLane 3.1 (the PDK renamed `LIB` to `CELL_LIBS`).
Use `--manual-pdk --pdk-root <path>`; `ciel` can fetch the PDK too.

## Results (nominal 50 MHz run)
Die 137 x 156 um. 585 standard cells (9366 um^2), 72 flops, 716 filler cells.

| Check | Result |
|---|---|
| Router DRC | 0 |
| Magic DRC | 0 |
| LVS (Netgen) | 0 differences |
| Antenna | 0 violations |
| KLayout vs Magic XOR | 0 differences |
| Setup WNS, slow 1.08 V / 125 C | +13.1 ns at a 20 ns clock |
| Hold WNS, fast 1.32 V / -40 C | +0.11 ns |
| Max slew / cap | 0 / 0 |
| Power, typ | about 0.49 mW at default activity |

Notes:
- **KLayout DRC was not run here.** The IHP deck needs KLayout >= 0.29 with Ruby; my sandbox only had 0.28 with Ruby or 0.30 without it, so I skipped that step (`--skip KLayout.DRC`). The Magic DRC and the router's DRC are clean. Run the full `make flow` on a machine with a complete KLayout (the Nix shell or IIC-OSIC-TOOLS have one) before treating the layout as signed off.
- 125 hold buffers were inserted, mostly on inputs (IO min input delay is 0).
- One max-fanout report on the CTS root buffer (`clkbuf_0_clk`, fanout 16 vs limit 8); it does not gate signoff.
- Setup slack of 13 ns means the design could be pushed well past 50 MHz: lower `CLOCK_PERIOD` and rerun.
