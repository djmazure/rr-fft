# rr_fft — pipelined streaming FFT/IFFT

A contract-first, RouteRTL-native FFT/IFFT core in VHDL-2008. One
parameterized entity covers both directions (FWD/INV is a runtime config
field, as in the Xilinx xfft). It covers the common xfft v9.1 streaming
configs (256-pt, 24-bit, pipelined streaming, truncation, natural order —
scaled and unscaled builds, each in either direction).

The included `rr_fft_xfft_shim` is a port-map adapter with the xfft v9.1
port shape, for designs that tolerate its differences. It is not a
drop-in replacement:

| Difference from xfft v9.1 | rr_fft |
|---|---|
| Latency, first input beat to first output beat | 58 cycles shorter (scaled, config 0x156) and 54 cycles shorter (unscaled, config 0xB1); signals aligned to the xfft output need new delays |
| Input `S_AXIS_DATA_TLAST` | ignored; frames are counted from reset |
| Framing-event outputs (`EVENT_*`) | tied low |
| Final frame of a stream | not flushed by the core: further input beats (for example zeros) must push it out |
| Backpressure | none: input `TREADY` is constant 1 and the output has no `TREADY` |

Published in the RouteRTL package registry as `routertl/fft`. License: MIT
(`LICENSE`).

## Highlights

- The whole datapath is plain, natively simulable VHDL: no encrypted
  vendor models and no C-model bridge in the simulation path.
- No vendor primitive is instantiated; all memories are inferred.
- Tested against a contract: every functional requirement in
  `requirements.yml` has at least one cocotb test, which checks the RTL
  bit-exact against the fixed-point oracle in `model/` for the stimulus it
  drives. Not every requirement is tested over its full input domain. For
  example, full-frame bit-exactness (FFT-REQ-001) is tested with scale
  schedules 0x155, 0x000, 0x156 and 0x157 only (the FFT-REQ-001 test itself
  drives 0x155); every other legal schedule is tested with DC frames only,
  which bypass the twiddle multipliers. The untested feature-matrix arms
  are listed in `requirements.yml` (`feature_matrix:`) and
  `docs/feature-matrix.md`.

## v1 scope (xfft-equivalent reference config)

| Axis | v1 | Door kept open |
|---|---|---|
| Transform length | 256 (package constant `C_LOG2N` = 8) | runtime N ≤ max (xfft-style) later |
| Data / twiddle width | 24 / 24 (package constants) | any widths |
| Direction | runtime FWD/INV via config stream | — |
| Scaling | runtime scale schedule (scaled) + unscaled bit-growth path | block-floating-point later |
| Rounding | truncation | convergent rounding as a generic later |
| Output order | natural (ping-pong reorder RAM) | bit-reversed option (cheaper) as a generic |
| Architecture | radix-2² SDF, 1 sample/clk | SSR / multi-path MDF later — stage interface kept SSR-clean |
| Interfaces | AXIS data in/out + AXIS config, `xk_index` on tuser, aclken | multichannel later |
| Fmax | **375 MHz hard** on xczu5cg-…-2 | — |
| Twiddle ROM | generic `G_TWIDDLE_ROM_STYLE`: `"distributed"` (default, LUTs) or `"block"` (first pair's ROM in block RAM) | — |

## Twiddle ROM style (`G_TWIDDLE_ROM_STYLE`)

A generic on `rr_fft_top` and on `rr_fft_xfft_shim` selects where the
first stage pair's twiddle ROM (192 words, the only large one) is held:

| Value | Twiddle ROM | Logic LUT | Block RAM tiles | Use when |
|---|---|---|---|---|
| `"distributed"` (default) | LUTs | as before | 1 (reorder RAM) | block RAM is short |
| `"block"` | 2 RAMB18 | about 175 fewer | 2 | logic LUT is short |

Output stream and latency are the same in both styles (FFT-REQ-040). Any
other value fails elaboration. Routed numbers per build:
`docs/timing/routed_ooc.json` (`targets/twiddle_block.yml` is the block
build).

## Verification strategy

Bit-exact to **its own fixed-point oracle** (`model/` — Python R2²SDF with
truncation semantics, itself proven against `np.fft` within scaling and
cross-checked against the Xilinx xfft bit-accurate C model). xfft-equivalence
at system level (SNR / tolerance), not bit level — see docs/ARCHITECTURE.md.
FFT→IFFT round-trip identity (within scaling) is a standing adversarial test.

Contract: `requirements.yml` — functional tier (FFT-REQ-*) plus the technical
tier (fmax / II / latency / resource caps) that drives technical closure.

## Repository layout

| Path | Content |
|---|---|
| `rtl/` | VHDL-2008 sources: `rr_fft_pkg`, `rr_fft_sdf_pair`, `rr_fft_reorder`, `rr_fft_top`, `rr_fft_xfft_shim` |
| `model/` | fixed-point oracle (the arithmetic spec), golden generators, oracle pytest suites, xfft C-model wrapper |
| `sim/cocotb/tests/` | cocotb tests, one or more per requirement |
| `sim/goldens/`, `model/vectors/` | minted fixtures and their input vectors |
| `requirements.yml` | functional and technical contract, feature matrix |
| `FDD.md` | design document: architecture, interfaces, data path, resources, verification |
| `docs/` | architecture notes, feature matrix, routed timing record |
| `project.yml`, `targets/` | RouteRTL project (scaled default) and the `unscaled` and `twiddle_block` build targets |
| `constraints/` | 375 MHz clock constraint |
| `demo/` | RouteWave viewer scripts for the two demonstration tests |

## Workflow

RouteRTL flow throughout (`pip install routertl`):

```sh
rr sources                      # resolved source list
rr sim run test_fft_core        # one cocotb module
rr sim run --all                # the whole suite
rr linting                      # RouteRTL VHDL style, profile routertl-vhdl-strict-provisional
rr contract report              # requirement and feature-matrix status
```

Simulation uses nvc and cocotb. The oracle tests run with pytest from
`model/` (`python3 -m pytest model`); the xfft C-model cross-checks skip
unless a Vivado install (or `$XILINX_VIVADO`) provides the C model.

Simulation results, waves and logs (`sim/results/`, `sim/cocotb/`,
`sim/work/`) are written by `rr sim run` and are not tracked.
