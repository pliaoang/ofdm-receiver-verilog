# DCIC Final Project: OFDM Receiver Design with Channel Estimation and Equalization

Verilog OFDM receiver (64-point streaming FFT, LS channel estimation, ZF equalization, QPSK/16-QAM) with MATLAB floating- and fixed-point models.

> **Course:** Digital Communication Integrated Circuits (COM519000), National Tsing Hua University, Fall 2025  |  Individual

## Overview

**Motivation.** A baseband OFDM receiver designed for an AWGN channel breaks down as soon as the
channel has more than one tap: every subcarrier gets its own complex gain, so the constellation is
rotated and scaled differently on each subcarrier. This project extends my OFDM receiver from an
earlier homework (CP-based timing, FFT, demapper) so that it works over a **2-tap Rayleigh fading
channel**:

- a frame structure that separates **timing synchronization (STF)** from **channel estimation (LTF)**,
- **least-squares (LS) channel estimation** from the LTF and **zero-forcing (ZF) equalization** per subcarrier,
- a floating-point model, a fixed-point model with a word-length study, a Verilog RTL
  implementation, and FPGA implementation on an Artix-7.

| Parameter | Value |
|---|---|
| FFT size / cyclic prefix | N = 64, CP = 16 (80 samples per OFDM symbol) |
| Modulation | QPSK (Gray), 16-QAM (Gray), unit average power |
| Channel | 2-tap Rayleigh, PDP [0.9, 0.1], normalized, fixed per frame, plus AWGN |
| Frame | 50 zero samples, STF (4 × 16), CP + LTF (16 + 64), CP + data (16 + 64) × N<sub>s</sub> |
| Estimation / equalization | LS from one LTF symbol (X<sub>p</sub>[k] = ±1), ZF |
| Fixed-point format | Q4.17 (21-bit signed, 17 fractional bits) throughout the datapath |
| FPGA target | Xilinx Artix-7 xc7a200tfbg484-1, 50 MHz constraint |

## Method

### Design flow

![Design flow from MATLAB to FPGA](figures/design_flow.png)

The receiver was developed from a floating-point MATLAB model, through a fixed-point model that sets the word length, to Verilog RTL that is checked against the MATLAB BER using the same quantized test vectors, and finally implemented on an FPGA.

### Receiver pipeline

![Receiver block diagram](figures/receiver_block_diagram.png)

![Channel estimation and ZF equalizer datapath](figures/channel_est_eq.png)

*Channel estimation and zero-forcing equalizer datapath: LS estimate from the LTF, H[k] storage, numerator Y·H\*, denominator |H|², divider and saturation.*

1. **Timing synchronization (floating-point model).** The STF is a 16-sample pattern repeated four
   times. The receiver computes the delayed-autocorrelation metric
   Γ(d) = |Σ y[d+n] y\*[d+n+16]|² / (Σ |y[d+n+16]|²)², smooths it with an 8-tap moving average, takes
   the falling edge at 40 % of the peak as the end of the STF, and backs off 4 samples into the CP so
   that the residual timing error only appears as a per-subcarrier phase ramp, which the channel
   estimate absorbs (`matlab/float_receiver.m`). In the RTL the synchronizer is bypassed and the
   testbench starts the stream at the LTF.
2. **CP removal and FFT.** A sample counter drops the first 16 samples of every 80. The FFT is a
   streaming radix-2 decimation-in-frequency pipeline: six cascaded stages
   (butterfly distance 32, 16, …, 1), each with a 64-entry ping-pong buffer, a twiddle ROM and one
   complex multiplier, followed by a ping-pong bit-reversal buffer. One sample per clock in and out.
3. **LS channel estimation.** The first OFDM symbol of the stream is the LTF. Because the LTF
   pilots are ±1, Ĥ[k] = Y<sub>LTF</sub>[k] / X<sub>p</sub>[k] reduces to a conditional sign flip using
   a 64-entry pilot ROM (`rtl/rom_ltf_ref.v`); no divider is needed for estimation.
4. **ZF equalization.** For every data subcarrier, X̂ = Y·Ĥ\* / |Ĥ|². The numerator and |Ĥ|² are
   computed at full precision (43 bits), split into magnitude and sign, and divided by two pipelined
   Xilinx Divider Generator cores (real and imaginary parts, 60-bit / 44-bit, sign carried in
   TUSER). The quotient is re-signed and saturated back to Q4.17.
5. **Demapping.** QPSK uses the sign bits. 16-QAM uses the sign bit plus a magnitude comparison
   against the decision boundary 2/√10 (= 82907 in Q4.17) on each axis.

The channel estimation and equalization module (`channel_est_eq.v`) and its two-state controller:

![Channel estimation and equalization block diagram](figures/channel_est_eq_block.png)

![Channel estimation FSM](figures/channel_est_fsm.png)

### Word-length choice

`matlab/test_fixpoint_sim.m` sweeps the fractional word length with 4 integer bits (including sign)
over the 2-tap channel and compares against the floating-point receiver:

![Fixed-point word-length sweep](figures/ber_fixed_point_wordlength.png)

- QPSK: Q4.8–Q4.10 show clear error floors; **Q4.11** is the first format that stays close to the
  floating-point curve up to 15 dB.
- 16-QAM: Q4.14 visibly degrades at 12–15 dB; **Q4.15–Q4.17** are within a fraction of a dB of the
  floating-point curve.
- I used a single format, **Q4.17 (WL = 21, FL = 17)**, for the whole datapath so that both schemes
  share one hardware configuration with margin. The 3 integer bits cover the peak amplitude of the
  unscaled FFT output under fading (|H[k]| ≤ √2 for the normalized 2-tap channel) plus noise.

The MATLAB fixed-point FFT scales by ½ per stage (1/64 overall) while the RTL FFT is unscaled, so at
the same word length the RTL keeps about 6 more bits of relative precision at the FFT output and
relies on the integer bits for headroom instead.

### Hardware architecture

![Receiver top level (Vivado RTL schematic)](figures/rx_top_schematic.png)

| Module | Role |
|---|---|
| `ofdm_rx_ctrl_frame.v` | Top level used by the testbench; timing sync is bypassed (sync outputs tied off) |
| `ofdm_rx_top.v` | Datapath: CP removal → FFT → channel estimation/equalization → demapper |
| `cp_remove.v` | Drops the 16 CP samples of every 80-sample symbol |
| `fft64_stream_top.v` | Six `fft_stage64_stream_rom` stages + bit reversal |
| `fft_stage64_stream_rom.v` | One radix-2 DIF stage with ping-pong buffers and twiddle ROM |
| `butterfly_dif.v`, `cplx_mul.v`, `twiddle_rom64.v` | Butterfly, Q4.17 complex multiplier, W<sub>64</sub><sup>k</sup> ROM |
| `fft64_bitrev.v` | `fft64_bitrev_pingpong`: bit-reversed to natural order |
| `channel_est_eq.v` | Two-state FSM (`S_WAIT_LTF` → `S_WAIT_DATA`), LS estimate, ZF numerator/denominator, two `div_gen_0` dividers, sign restore and saturation |
| `rom_ltf_ref.v` | LTF pilot signs X<sub>p</sub>[k] |
| `demap_qpsk.v`, `demap_qam.v` | Hard-decision demappers |

## Results

### Floating-point receiver

![Floating-point BER](figures/ber_float.png)

Black: ideal timing over AWGN; blue: STF timing sync over AWGN; red: STF timing sync over the 2-tap
Rayleigh channel (x-axis: SNR in dB). With STF-based timing the AWGN BER stays on the ideal-timing
curve, i.e. the early-sampling offset is fully absorbed by the LS channel estimate. The 2-tap channel
costs about 1.5 dB for QPSK at BER 10⁻² (ZF noise enhancement on faded subcarriers) and little for
16-QAM in this SNR range.

### MATLAB models vs. Verilog RTL

![MATLAB vs. Verilog BER](figures/ber_matlab_vs_rtl_course_report.png)

`matlab/gen_vec_verilog_quick.m` quantizes 100-symbol frames (one fixed 2-tap channel, SNR 0–15 dB)
to Q4.17 hex files (`vectors/`) together with the transmitted bits. The frame-level testbench
`tb/tb_ofdm_rx_ctrl_frame.v` skips the delay and STF, streams the samples into the RTL starting at
the LTF, and counts bit errors against the golden bits. `matlab/test_verilog_sim.m` plots the RTL
results (`results/qpsk_verilog.txt`, `results/qam_verilog.txt`) against the MATLAB ideal, floating-point
and fixed-point curves (`results/qpsk_matlab.txt`, `results/qam_matlab.txt`).

BER of the RTL as submitted (course report):

| SNR (dB) | 0 | 3 | 6 | 9 | 12 | 15 |
|---|---:|---:|---:|---:|---:|---:|
| QPSK, RTL | 3.43e-1 | 2.12e-1 | 1.36e-1 | 6.70e-2 | 1.93e-2 | 3.28e-3 |
| 16-QAM, RTL | 2.20e-1 | 2.11e-1 | 2.00e-1 | 1.91e-1 | 1.85e-1 | 1.84e-1 |

QPSK in RTL follows the MATLAB curves down to 3.3 × 10⁻³ at 15 dB. 16-QAM in RTL stays at a BER of
about 0.18–0.22 over the whole SNR range, i.e. an error floor, while the fixed-point MATLAB model
reaches 3.7 × 10⁻² at 15 dB.

### Post-submission fix

The 16-QAM error floor came from one line in `rtl/channel_est_eq.v`. The Divider Generator pads the
quotient and remainder fields of `m_axis_dout_tdata` to byte boundaries, so the 60-bit quotient sits
at `[107:48]`, but the submitted RTL read `[103:44]` — 16 times the quotient. QPSK decisions only use
the sign and were unaffected; 16-QAM magnitude decisions saturated to the outer ring. After the
submission the slice was corrected (separate commit) and both versions were re-simulated in Vivado
XSim with the Divider Generator IP on the same vectors:

![MATLAB models vs. Verilog RTL after the fix](figures/ber_matlab_vs_rtl_after_fix.png)

*Same plot as above (`matlab/test_verilog_sim.m`) with the RTL BER after the fix. The MATLAB curves come from 2,000-symbol MATLAB runs; the RTL points come from the 100-symbol test vectors in `vectors/`.*

| SNR (dB) | 0 | 3 | 6 | 9 | 12 | 15 |
|---|---:|---:|---:|---:|---:|---:|
| QPSK, submitted | 4322 | 3357 | 1801 | 934 | 119 | 42 |
| QPSK, fixed | 4322 | 3357 | 1801 | 934 | 119 | 42 |
| 16-QAM, submitted | 10873 | 9498 | 8752 | 7497 | 6873 | 6543 |
| 16-QAM, fixed | 10426 | 8468 | 6884 | 4498 | 3074 | **1333** |

*Bit errors out of 12,800 (QPSK) and 25,600 (16-QAM) bits per SNR point; raw numbers in
`results/ber_rtl_xsim.txt`. With the fix, 16-QAM BER falls with SNR to 5.2 × 10⁻² at 15 dB instead of
flattening out, and QPSK is unchanged.*

`tb/tb_channel_est_eq.v` is a unit test for `channel_est_eq`: it feeds a known LTF and data symbol
(real channel H = 0.5, complex channel H = 0.5 + 0.5j) and compares the equalized outputs with the
expected values within ±5 LSB.

### FPGA implementation (Vivado)

Post-implementation results for the complete receiver on **xc7a200tfbg484-1** with a 50 MHz clock
constraint, as submitted and re-implemented after the fix:

| Metric | As submitted | After the fix |
|---|---|---|
| Clock constraint | 20.00 ns (50 MHz) | 20.00 ns (50 MHz) |
| Worst negative slack (setup) | +0.358 ns → F<sub>max</sub> ≈ **50.9 MHz** | +0.316 ns → F<sub>max</sub> ≈ 50.8 MHz |
| Worst hold slack | +0.027 ns, all constraints met | +0.016 ns, all constraints met |
| Slice LUTs | 46,578 / 134,600 (34.6 %) | 46,495 (34.5 %) |
| Flip-flops | 57,038 / 269,200 (21.2 %) | 57,330 (21.3 %) |
| DSP48E1 | 30 / 740 (4.1 %) | 30 |
| LUTRAM | 6 / 46,200 | 6 |
| I/O | 117 / 285 (41.1 %) | 117 |

Compared with the HW4 receiver (no equalizer), the DSP count grows from 12 to 30 because of the ZF
numerator/denominator multipliers and the dividers. Most of the flip-flops are the FFT and
bit-reversal ping-pong buffers, which are implemented as register arrays
(7 × 4 × 64 × 21 bits ≈ 37.6 k).

**Throughput.** The datapath accepts one complex sample per clock and an OFDM symbol is 80 samples
carrying 64 subcarriers:

| | Bits per symbol | Throughput at 50.9 MHz |
|---|---|---|
| QPSK | 64 × 2 = 128 | 128 / 80 × 50.9 MHz ≈ **81.5 Mb/s** |
| 16-QAM | 64 × 4 = 256 | 256 / 80 × 50.9 MHz ≈ **162.9 Mb/s** |

<details>
<summary>Vivado timing and utilization screenshots</summary>

![Timing summary](figures/vivado_timing_summary.png)
![Utilization summary](figures/vivado_utilization.png)

</details>

## Usage

### RTL simulation (Vivado)

1. Add `rtl/*.v` and `tb/*.v` to a Vivado project.
2. Generate a Divider Generator IP named `div_gen_0`: Radix-2, unsigned, 60-bit dividend / 44-bit
   divisor, remainder output, 1-bit dividend TUSER (carries the sign).
3. Point `FILE_RE`, `FILE_IM` and `FILE_GOLD` at the top of `tb/tb_ofdm_rx_ctrl_frame.v` to the
   vector files in `vectors/` (QPSK or 16-QAM, one SNR point), and set `MOD_SCHEME` (0 = QPSK,
   1 = 16-QAM) in the testbench.
4. Run behavioral simulation of `tb_ofdm_rx_ctrl_frame`; it prints the number of checked bits, bit
   errors and the BER.

### MATLAB models (run from `matlab/`)

| Script | What it does |
|---|---|
| `test_float_sim.m` | Floating-point BER: ideal timing, STF sync (AWGN), STF sync (2-tap) |
| `test_fixpoint_sim.m` | Word-length sweep; writes `qpsk_matlab.txt`, `qam_matlab.txt` (copies in `results/`) |
| `gen_vec_verilog_quick.m` | Writes the Q4.17 input vectors and golden bits to `./tx_matlab_quick/` (copies in `vectors/`) |
| `test_verilog_sim.m` | Plots the MATLAB vs. Verilog comparison |
| `generate_twiddle.m`, `gen_rom_content.m` | Print the Verilog for `twiddle_rom64.v` and `rom_ltf_ref.v` |

## Project Structure

```
ofdm-receiver-verilog/
├── matlab/      transmitter + channel model, float/fixed-point receivers, vector generation, BER scripts
├── rtl/         Verilog receiver (CP removal, streaming FFT, LS/ZF equalizer, demappers)
├── tb/          frame-level BER testbench and channel-estimator unit test
├── vectors/     Q4.17 input samples and golden bits (QPSK/16-QAM, 0..15 dB, 100 symbols)
├── results/     BER tables from the MATLAB and Verilog runs (incl. XSim re-run before/after the fix)
└── figures/     figures used in this README
```
