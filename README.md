# UART RTL-to-GDSII — IHP SG13G2 (130 nm)

An 8N1 UART transmitter and receiver taken from synthesizable Verilog RTL through an open-source digital implementation flow to GDSII using the IHP SG13G2 130 nm process.

## Physical layout

![UART core physical layout](docs/images/uart_core_layout.png)

The image is the final physical-layout view. The generated GDSII database is available at [`final/gds/uart_core.gds`](final/gds/uart_core.gds).

## Design and implementation flow

| Stage | Tool / artifact |
|---|---|
| RTL | Verilog (`rtl/uart_core.v`) |
| Functional verification | Icarus Verilog; self-checking testbench (`tb/tb_uart_core.v`) |
| Lint | Verilator (through LibreLane configuration) |
| Synthesis | Yosys, invoked by LibreLane |
| Floorplanning, placement, CTS and routing | OpenROAD / LibreLane |
| Static timing and parasitic extraction | OpenSTA / OpenROAD RCX |
| GDS stream-out and layout inspection | Magic and KLayout |
| DRC / LVS | OpenROAD router checks, Magic DRC and Netgen LVS |

## Repository structure

```text
.
├── rtl/                  # UART RTL
├── tb/                   # Self-checking testbench
├── scripts/              # Quick synthesis helper
├── librelane/            # Physical-design flow configuration
├── final/
│   ├── gds/              # Final GDSII
│   ├── def/              # Final DEF
│   ├── lef/              # Abstract layout view
│   ├── lib/              # Timing libraries (PVT corners)
│   ├── sdf/              # Timing annotation (PVT corners)
│   ├── spef/             # Extracted parasitics
│   ├── metrics.csv       # Flow metrics
│   ├── metrics.json      # Machine-readable flow metrics
│   └── flow.log          # Implementation log
├── docs/images/          # README layout image
├── Makefile
└── README.md
```

## Run

### RTL simulation

```sh
make sim
```

The checked-in testbench is self-checking. The recorded run reported `TB PASSED: 269 checks`.

### Quick synthesis estimate

```sh
make synth
```

### Full RTL-to-GDS flow

The flow expects LibreLane and the IHP SG13G2 PDK. By default, the Makefile expects the PDK at `../IHP-Open-PDK`; override `PDK_ROOT` if it is installed elsewhere.

```sh
make flow PDK_ROOT=/path/to/IHP-Open-PDK
```

### View the GDS

```sh
make view PDK_ROOT=/path/to/IHP-Open-PDK
```

Tool versions used for the recorded run: LibreLane 3.0.17 and the IHP-Open-PDK revision `c4b8b4e5e7a05f375cca3815d51b3a37721fbf5c`. The original flow notes recommend a matched LibreLane / PDK environment, such as the LibreLane Nix shell or IIC-OSIC-TOOLS container.

## Recorded implementation results

The following values are taken from the included nominal 50 MHz run and its project notes; they are not independent re-measurements.

| Metric | Recorded result |
|---|---:|
| Target clock period | 20 ns (50 MHz) |
| Die dimensions | 137 × 156 µm |
| Standard cells | 585 |
| Standard-cell area | 9,366 µm² |
| Flip-flops | 72 |
| Filler cells | 716 |
| Router DRC | 0 violations |
| Magic DRC | 0 violations |
| Netgen LVS | 0 differences |
| Antenna | 0 violations |
| KLayout vs. Magic XOR | 0 differences |
| Setup WNS, slow corner (1.08 V / 125 °C) | +13.1 ns |
| Hold WNS, fast corner (1.32 V / −40 °C) | +0.11 ns |
| Typical-corner power estimate | ~0.49 mW at default activity |

### Verification scope and limitations

- **KLayout DRC was not run** in the recorded environment. The project notes report a KLayout / Ruby version mismatch and that this step was skipped. The zero-violation DRC results above refer to the router checks and Magic DRC, not KLayout DRC.
- The recorded notes report 125 hold buffers, mostly on inputs, because the configured minimum input delay is zero.
- A CTS root-buffer max-fanout report was noted (fanout 16 against a limit of 8); it did not gate the recorded flow.
- Treat these as results from the supplied run, not as a claim of foundry sign-off or tape-out readiness. Re-run the complete flow in a compatible environment before making a sign-off claim.

## Notes

- `CLOCK_PERIOD` is set to 20 ns in `librelane/config.yaml`.
- The design targets the IHP SG13G2 130 nm PDK.
- The checked-in `final/` directory is a snapshot of generated implementation outputs. `make clean` removes `final/` and local run data; preserve a copy before using that target if you want to retain the snapshot.
