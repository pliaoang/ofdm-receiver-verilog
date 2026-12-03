#!/usr/bin/env bash
# Run the frame-level testbench for QPSK and 16-QAM over all SNR points with
# Icarus Verilog and collect the BER into ../results/ber_rtl_iverilog.txt.
#
# Usage (from the repository root or from sim/):
#   bash sim/run_iverilog.sh
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p build

# 1. Unit test of the channel estimator / equalizer
iverilog -g2005 -o build/tb_eq.vvp -s tb_channel_est_eq \
  ../rtl/channel_est_eq.v ../rtl/rom_ltf_ref.v div_gen_0_model.v \
  ../tb/tb_channel_est_eq.v 2> build/iverilog_warnings.log
vvp -n build/tb_eq.vvp | grep -E 'PASS|FAIL|ERROR'

# 2. Frame-level BER sweep
OUT=../results/ber_rtl_iverilog.txt
SNRS="0 3 6 9 12 15"
SRCS="../rtl/*.v div_gen_0_model.v ../tb/tb_ofdm_rx_ctrl_frame.v"

echo "# scheme snr_db bits bit_errors symbols symbol_errors ber" > "$OUT"
for MOD in 0 1; do
  for SNR in $SNRS; do
    iverilog -g2005 -o build/tb_frame.vvp -s tb_ofdm_rx_ctrl_frame \
      -P tb_ofdm_rx_ctrl_frame.MOD_SCHEME=$MOD \
      -P tb_ofdm_rx_ctrl_frame.SNR_DB=$SNR \
      $SRCS 2> build/iverilog_warnings.log
    LINE=$(vvp -n build/tb_frame.vvp +VEC_DIR=../vectors | grep '^RESULT')
    echo "$LINE" | awk '{ printf "%-5s %2d %6d %6d %5d %5d %.6e\n", $2, $3, $4, $5, $6, $7, ($4 > 0 ? $5 / $4 : 0) }' | tee -a "$OUT"
  done
done
echo "Saved $OUT"
