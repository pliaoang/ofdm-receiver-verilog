"""Floating-point reference vs. Verilog RTL BER on the same test vectors.

1. Runs a double-precision reference receiver (numpy re-implementation of the
   ideal-timing path of matlab/float_receiver.m: CP removal, FFT, LS estimate
   from the LTF, ZF equalization, hard demapping) directly on the hex vectors
   in vectors/ and compares against the golden bits.
   -> results/ber_float_reference.txt
2. Plots it together with the RTL BER from sim/run_iverilog.sh
   (results/ber_rtl_iverilog.txt).
   -> figures/ber_float_vs_rtl.png

Usage (from the repository root, after `bash sim/run_iverilog.sh`):
    python sim/plot_ber.py
"""
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
VEC = ROOT / "vectors"
RES = ROOT / "results"

WL, FL = 21, 17
N, N_CP = 64, 16
SKIP = 50 + 64  # zero padding + STF, same as the testbench
NS_DATA = 100
SNRS = [0, 3, 6, 9, 12, 15]


def read_hex_signed(path):
    v = np.array([int(s, 16) for s in path.read_text().split()], dtype=np.int64)
    v[v >= 2 ** (WL - 1)] -= 2 ** WL
    return v


def float_reference(scheme, snr):
    tag = f"{scheme}_Ns{NS_DATA}_SNR{snr:02d}"
    y = (read_hex_signed(VEC / f"ofdm_in_re_{tag}.hex")
         + 1j * read_hex_signed(VEC / f"ofdm_in_im_{tag}.hex")) / 2 ** FL
    gold = np.array([int(s, 16) for s in (VEC / f"ofdm_gold_bits_{tag}.hex").read_text().split()])
    xp = np.sign(read_hex_signed(VEC / "ltf_ref_re.hex")).astype(float)

    y = y[SKIP:SKIP + (NS_DATA + 1) * (N + N_CP)].reshape(NS_DATA + 1, N + N_CP)
    Y = np.fft.fft(y[:, N_CP:], axis=1)            # remove CP, 64-pt FFT
    H = Y[0] / xp                                  # LS estimate from the LTF
    X = Y[1:] / H                                  # ZF equalization
    X = X.reshape(-1)

    if scheme == "QPSK":
        b1, b0 = (X.real < 0), (X.imag < 0)
        sym = 2 * b1 + b0
        bits_per_sym = 2
    else:
        r = X * np.sqrt(10)
        sym = (8 * (r.real >= 0) + 4 * (np.abs(r.real) <= 2)
               + 2 * (r.imag >= 0) + 1 * (np.abs(r.imag) <= 2))
        bits_per_sym = 4
    diff = np.bitwise_xor(sym.astype(int), gold[:sym.size])
    bit_err = int(sum(bin(d).count("1") for d in diff))
    return bit_err, sym.size * bits_per_sym


def load_rtl():
    out = {}
    with open(RES / "ber_rtl_iverilog.txt") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            scheme, snr, bits, errs, *_ = line.split()
            d = out.setdefault(scheme, {"snr": [], "ber": []})
            d["snr"].append(int(snr))
            d["ber"].append(int(errs) / int(bits))
    return out


def main():
    ref = {}
    lines = ["# scheme snr_db bits bit_errors ber   (numpy float reference, ideal timing)"]
    for scheme in ("QPSK", "QAM16"):
        ref[scheme] = {"snr": [], "ber": []}
        for snr in SNRS:
            errs, bits = float_reference(scheme, snr)
            ref[scheme]["snr"].append(snr)
            ref[scheme]["ber"].append(errs / bits)
            lines.append(f"{scheme:<5} {snr:2d} {bits:6d} {errs:6d} {errs / bits:.6e}")
    (RES / "ber_float_reference.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))

    rtl = load_rtl()

    # Categorical slots 1 and 3 (blue, aqua); identity is also carried by
    # marker shape, line style and the legend.
    c_float, c_rtl = "#2a78d6", "#1baf7a"
    ink, muted, grid = "#1f1f1e", "#5f5e5a", "#e4e3df"
    plt.rcParams.update({
        "font.size": 10, "axes.edgecolor": muted, "axes.labelcolor": ink,
        "xtick.color": muted, "ytick.color": muted, "text.color": ink,
    })
    fig, axes = plt.subplots(1, 2, figsize=(10, 4.2))
    titles = {"QPSK": "QPSK", "QAM16": "16-QAM"}
    for ax, scheme in zip(axes, ("QPSK", "QAM16")):
        # Open circles for the reference, small filled triangles for the RTL,
        # so both stay visible where the curves coincide.
        ax.semilogy(ref[scheme]["snr"], ref[scheme]["ber"], color=c_float, lw=2,
                    marker="o", ms=12, mfc="white", mew=2, label="Floating-point reference")
        ax.semilogy(rtl[scheme]["snr"], rtl[scheme]["ber"], color=c_rtl, lw=1.5,
                    ls="--", marker="^", ms=6, label="Verilog RTL, Q4.17")
        ax.set_ylim(1e-3, 1)
        ax.set_title(f"{titles[scheme]}, 2-tap Rayleigh, LS + ZF", fontsize=11, color=ink)
        ax.set_xlabel("SNR (dB)")
        ax.set_ylabel("Bit error rate")
        ax.set_xticks(SNRS)
        ax.grid(True, which="major", color=grid, lw=0.8)
        ax.grid(True, which="minor", color=grid, lw=0.4, alpha=0.6)
        for side in ("top", "right"):
            ax.spines[side].set_visible(False)
        ax.legend(loc="lower left", frameon=False, fontsize=9)
    fig.suptitle("Same 100-symbol test vectors through a floating-point receiver and the RTL",
                 fontsize=11, color=muted)
    fig.tight_layout()
    out = ROOT / "figures" / "ber_float_vs_rtl.png"
    fig.savefig(out, dpi=150, facecolor="white")
    print(f"Saved {out}")


if __name__ == "__main__":
    main()
