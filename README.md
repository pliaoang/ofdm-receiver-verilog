# DCIC Final Project: OFDM Receiver Design with Channel Estimation and Equalization

Verilog OFDM receiver (64-point streaming FFT, LS channel estimation, ZF equalization, QPSK/16-QAM) with MATLAB floating- and fixed-point models.

> Course: Digital Communication Integrated Circuits (COM519000), National Tsing Hua University, Fall 2025 | Individual

📄 **Project report:** [docs/report.pdf](docs/report.pdf)

![BER of a floating-point reference receiver and the Verilog RTL on the same test vectors](figures/ber_float_vs_rtl.png)

*The same 100-symbol frames (2-tap Rayleigh channel, SNR 0–15 dB) through a double-precision
LS/ZF reference receiver and through the 21-bit Verilog RTL: identical bit-error counts for QPSK at
every SNR and within ±1 bit error (out of 25,600) for 16-QAM.*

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

**My contribution (individual project).** I wrote the MATLAB transmitter/channel model, the
floating-point and fixed-point receivers, the test-vector generator, and the RTL. The CP-removal,
FFT and demapper blocks are carried over from my HW4 receiver; the channel estimator/equalizer
(`rtl/channel_est_eq.v`), the receiver top level and the frame-level testbench are new in this
project. When preparing this repository I added an Icarus Verilog flow (with a behavioral model of
the Xilinx divider), a floating-point reference check on the test vectors, and Vivado Tcl scripts.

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

### Receiver pipeline

```mermaid
flowchart LR
    ADC["ADC samples<br/>Q4.17 I/Q"] --> SYNC["Timing sync<br/>STF autocorrelation<br/>(MATLAB model;<br/>bypassed in RTL)"]
    SYNC --> CP["CP removal<br/>cp_remove"]
    CP --> FFT["64-pt streaming<br/>radix-2 DIF FFT<br/>+ bit reversal"]
    FFT -->|"LTF symbol"| LS["LS estimate<br/>H = Y · Xp<br/>(sign flip, Xp = ±1)"]
    LS --> HMEM[("H[k] store<br/>64 × complex")]
    FFT -->|"data symbols"| ZF["ZF equalizer<br/>X = Y·conj(H) / |H|²"]
    HMEM --> ZF
    ZF --> DEMAP["Hard demapper<br/>QPSK / 16-QAM"]
    DEMAP --> BITS["bits"]
```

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

### Floating point vs. RTL on identical vectors

`matlab/gen_vec_verilog_quick.m` quantizes 100-symbol frames (one fixed 2-tap channel, SNR 0–15 dB)
to Q4.17 hex files in `vectors/`, together with the transmitted bits. The testbench
`tb/tb_ofdm_rx_ctrl_frame.v` streams them into the RTL and counts bit errors against the golden
bits; `sim/plot_ber.py` runs a double-precision LS/ZF receiver (the ideal-timing path of
`matlab/float_receiver.m`, re-written in numpy) on the very same files. Both start at the known LTF
position.

| SNR (dB) | QPSK float | QPSK RTL | 16-QAM float | 16-QAM RTL |
|---:|---:|---:|---:|---:|
| 0  | 4322 (3.38e-1) | 4322 (3.38e-1) | 10426 (4.07e-1) | 10426 (4.07e-1) |
| 3  | 3357 (2.62e-1) | 3357 (2.62e-1) | 8467 (3.31e-1)  | 8468 (3.31e-1)  |
| 6  | 1801 (1.41e-1) | 1801 (1.41e-1) | 6883 (2.69e-1)  | 6884 (2.69e-1)  |
| 9  | 934 (7.30e-2)  | 934 (7.30e-2)  | 4499 (1.76e-1)  | 4498 (1.76e-1)  |
| 12 | 119 (9.30e-3)  | 119 (9.30e-3)  | 3074 (1.20e-1)  | 3074 (1.20e-1)  |
| 15 | 42 (3.28e-3)   | 42 (3.28e-3)   | 1333 (5.21e-2)  | 1333 (5.21e-2)  |

*Bit errors (BER) out of 12,800 QPSK bits and 25,600 16-QAM bits per SNR point; raw numbers in
`results/ber_float_reference.txt` and `results/ber_rtl_iverilog.txt`. The QPSK 0/15 dB and 16-QAM
0/15 dB points were also run in Vivado XSim with the real Xilinx divider IP and give identical counts.*

At Q4.17 the hardware datapath (unscaled FFT, full-precision ZF numerator, 60/44-bit divider,
saturation to 21 bits) is practically lossless with respect to floating point; the remaining BER is
set by the channel, the single-LTF estimate and ZF. Note that `generate_transmit_signal.m` measures
signal power over the whole frame, including the STF, whose samples are about 18 dB stronger than the
OFDM samples; in these short 100-symbol frames the data SNR is therefore about 1.7 dB below the
nominal value, which shifts these curves to the right of the 2,000-symbol MATLAB runs.

**Post-submission fix.** The course report (Fig. 13, `figures/ber_matlab_vs_rtl_course_report.png`)
showed a 16-QAM error floor in the RTL. Re-running the testbench against the real Xilinx IP traced it
to the bit slice that reads the quotient from the divider output: the IP pads the quotient and
remainder fields separately to byte boundaries, so the quotient is in `m_axis_dout_tdata[107:48]`,
while the submitted RTL read `[103:44]` (16 × the quotient). Sign-only QPSK decisions were unaffected;
16-QAM magnitude decisions saturated to the outer ring. The one-line fix is a separate commit; the
numbers above are after the fix (16-QAM at 15 dB: 6,543 → 1,333 bit errors).

### Unit test

`tb/tb_channel_est_eq.v` feeds a known LTF and data symbol into `channel_est_eq` (real channel
H = 0.5·X<sub>p</sub>, complex channel H = (0.5 + 0.5j)·X<sub>p</sub>) and checks all 128 equalized
outputs against Y/H: **PASS, every output within ±5 LSB**.

### FPGA implementation (Vivado)

Post-implementation results from the course report for the complete receiver on
**xc7a200tfbg484-1** with a 50 MHz clock constraint (design as submitted; not re-run after the
divider-slice fix, which only changes which output bits are used):

| Metric | Value |
|---|---|
| Clock constraint | 20.00 ns (50 MHz) |
| Worst negative slack (setup) | +0.358 ns → F<sub>max</sub> ≈ 1 / (20 − 0.358) ns ≈ **50.9 MHz** |
| Worst hold slack | +0.027 ns, all constraints met |
| Slice LUTs | 46,578 / 134,600 (34.6 %) |
| Flip-flops | 57,038 / 269,200 (21.2 %) |
| DSP48E1 | 30 / 740 (4.1 %) |
| LUTRAM | 6 / 46,200 |
| I/O | 117 / 285 (41.1 %) |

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

### RTL simulation with Icarus Verilog (no Vivado needed)

`sim/div_gen_0_model.v` is a behavioral stand-in for the Xilinx divider IP with the same output
bit layout.

```bash
bash sim/run_iverilog.sh          # unit test + QPSK/16-QAM sweep over 0..15 dB
python sim/plot_ber.py            # float reference + figures/ber_float_vs_rtl.png
```

A single point by hand:

```bash
cd sim
iverilog -g2005 -o build/tb.vvp -s tb_ofdm_rx_ctrl_frame \
  -P tb_ofdm_rx_ctrl_frame.MOD_SCHEME=1 -P tb_ofdm_rx_ctrl_frame.SNR_DB=15 \
  ../rtl/*.v div_gen_0_model.v ../tb/tb_ofdm_rx_ctrl_frame.v
vvp -n build/tb.vvp +VEC_DIR=../vectors
```

### RTL simulation in Vivado XSim (real divider IP)

```bash
# MOD_SCHEME (0 = QPSK, 1 = 16-QAM) followed by one or more SNR points
vivado -mode batch -source scripts/run_xsim.tcl -tclargs 1 0 15
```

The script creates a throw-away project under `build/`, generates `div_gen_0` with
`scripts/create_div_gen_ip.tcl` (Radix-2, unsigned 60/44-bit, remainder output, 1-bit dividend
TUSER), sets the testbench generics and the `+VEC_DIR` plusarg, and prints the result line. For
synthesis, add `rtl/*.v` to a project and `source scripts/create_div_gen_ip.tcl`.

### MATLAB models (run from `matlab/`)

| Script | What it does |
|---|---|
| `test_float_sim.m` | Floating-point BER: ideal timing, STF sync (AWGN), STF sync (2-tap) |
| `test_fixpoint_sim.m` | Word-length sweep; writes `results/qpsk_matlab.txt`, `results/qam_matlab.txt` |
| `gen_vec_verilog_quick.m` | Writes the Q4.17 input vectors and golden bits to `vectors/` |
| `test_verilog_sim.m` | Plots the course-report MATLAB vs. Verilog comparison |
| `generate_twiddle.m`, `gen_rom_content.m` | Print the Verilog for `twiddle_rom64.v` and `rom_ltf_ref.v` |

## Project Structure

```
ofdm-receiver-verilog/
├── matlab/      transmitter + channel model, float/fixed-point receivers, vector generation, BER scripts
├── rtl/         Verilog receiver (CP removal, streaming FFT, LS/ZF equalizer, demappers)
├── tb/          frame-level BER testbench and channel-estimator unit test
├── sim/         Icarus Verilog flow: divider behavioral model, sweep script, float reference + plot
├── scripts/     Vivado Tcl: divider IP generation, XSim batch run
├── vectors/     Q4.17 input samples and golden bits (QPSK/16-QAM, 0..15 dB, 100 symbols)
├── results/     BER tables (course MATLAB/Verilog runs, float reference, RTL re-run)
├── figures/     report figures and plots used in this README
└── docs/        project report (PDF)
```
