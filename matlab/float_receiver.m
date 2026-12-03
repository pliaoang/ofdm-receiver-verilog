function [d0, bits_eq, K, bits_noce, H_hat, Yd, Xeq] = float_receiver( ...
    y, N, N_cp, scheme, sc, Xp_tx, sigma2, use_sync, d0_override, do_plot, snr_val, case_name)

    if nargin < 8 || isempty(use_sync), use_sync = false; end
    if nargin < 9, d0_override = []; end
    if nargin < 10, do_plot = false; end
    if nargin < 11, snr_val = 0; end
    if nargin < 12, case_name = ''; end

    L = length(y);
    symbol_len = N + N_cp;
    
    bits_eq = []; bits_noce = []; H_hat = []; Yd = []; Xeq = [];

    % 1. TIMING SYNC (Find STF End -> Start of LTF)
    if ~isempty(d0_override)
        d0 = d0_override;
    elseif ~use_sync
        d0 = 100 + 64 + 1; 
    else
        % Robust STF Sync [A A A A]
        L_corr = 16; W = 16;
        d_search_max = min(L - (W + L_corr) - 1, 400); 
        if d_search_max < 1, K=0; d0=1; return; end

        Gamma = zeros(d_search_max, 1);
        for d = 1:d_search_max
            a = y(d : d + W - 1);
            b = y(d + L_corr : d + L_corr + W - 1);
            P_val = sum(a .* conj(b));
            R_val = sum(abs(b).^2);
            Gamma(d) = (abs(P_val)^2) / (R_val^2 + 1e-12);
        end
        
        Gamma_s = movmean(Gamma, 8); 
        [gmax, d_peak_idx] = max(Gamma_s);
        
        % Falling Edge Detection
        threshold = 0.4 * gmax;
        d_fall = -1;
        for k = d_peak_idx : length(Gamma_s)
            if Gamma_s(k) < threshold
                d_fall = k;
                break;
            end
        end
        if d_fall == -1, d_fall = d_peak_idx; end

        % Offset Correction:
        % d_fall is end of STF. Target is Start of LTF CP.
        % We subtract 4 to ensure Early Sampling.
        d0 = d_fall - 4; 

        if do_plot
             plot_gamma(Gamma_s, d_peak_idx, d0, snr_val, case_name, threshold, d_fall);
        end
    end

    if d0 + symbol_len > L, K = 0; return; end

    % 2. Slicing
    K = floor((L - d0 + 1) / symbol_len);
    if K < 2, return; end

    len_after = K * symbol_len;
    x_s_cp = y(d0 : d0 + len_after - 1);

    % Remove CP
    x_s_no_cp = zeros(N*K, 1);
    for s = 0:K-1
        blk_cp = x_s_cp(s*symbol_len + 1 : s*symbol_len + symbol_len);
        x_s_no_cp(s*N + 1 : s*N + N) = blk_cp(N_cp+1 : N_cp+N);
    end

    % FFT
    x_p_rx = reshape(x_s_no_cp, [N, K]);
    X_rx = zeros(N, K);
    for s = 1:K
        X_rx(:, s) = fft_cooley_tukey(x_p_rx(:, s));
    end

    % 3. Channel Estimation & Equalization
    % Symbol 1 is LTF (Preamble)
    Y_ltf = X_rx(:, 1);
    % Symbol 2..K are Data
    Yd    = X_rx(:, 2:K);

    bits_noce = modem_demap(Yd(:), scheme, sc);

    % LS Estimate using LTF
    H_ls = Y_ltf ./ (Xp_tx + 1e-12);
    H_hat = H_ls; 

    % % MMSE EQ
    % N0_fd = N * sigma2; 
    % H_sq = abs(H_hat).^2;
    % denom = H_sq + N0_fd + 1e-12;
    % W = conj(H_hat) ./ denom;
    % Xmmse = W .* Yd;
    % 
    % beta = H_sq ./ denom; 
    % Xeq = Xmmse ./ (beta + 1e-3);

    % --- Zero-Forcing (ZF)  ---
    H_sq = abs(H_hat).^2;
    denom = H_sq + 1e-12; %
    W = conj(H_hat) ./ denom;
    Xeq = W .* Yd;
    bits_eq = modem_demap(Xeq(:), scheme, sc);
end

function plot_gamma(Gamma, d_peak, d0_chosen, snr, case_name, thr, d_fall)
    figure; 
    plot(Gamma, 'LineWidth', 1.5); hold on;
    yline(thr, 'k--', 'Threshold');
    xline(d_peak, 'r--', 'Peak');
    xline(d_fall, 'm-', 'Detected End');
    xline(d0_chosen, 'g-', 'd0');
    xline(165, 'b:', 'Ideal (165)');
    grid on;
    title(sprintf('STF Metric | %s SNR=%d dB | Offset=%d', case_name, snr, d0_chosen-165));
    xlabel('Sample Index'); ylabel('\Gamma');
end

function x = fft_cooley_tukey(x)
    x = x(:); N = 64; NU = log2(N); W = exp(-1j*2*pi/N);
    N2 = N/2; NU1 = NU - 1;
    for stage = 1:NU
        for k = 0:2*N2:N-1
            for I = 1:N2
                M = floor(k/(2^NU1)); P = IBR(M, NU);
                T1 = W^P * x(k+I+N2);
                x(k+I+N2) = x(k+I) - T1; x(k+I) = x(k+I) + T1;
            end
        end
        N2 = N2/2; NU1 = NU1 - 1;
    end
    for k = 0:N-1
        i = IBR(k, NU); if i > k, T3 = x(k+1); x(k+1) = x(i+1); x(i+1) = T3; end
    end
end
function r = IBR(M, NU)
    r = 0; for i = 1:NU, J2 = floor(M/2); r = 2*r + (M-2*J2); M = J2; end
end

function bits = modem_demap(symbols, scheme, sc)
    scheme = upper(string(scheme));
    symbols = symbols ./ sc;
    switch scheme
        case "QPSK"
            bits = zeros(2*numel(symbols),1);
            I = real(symbols); Q = imag(symbols);
            bits(1:2:end) = I < 0; 
            bits(2:2:end) = Q < 0;
        case "QAM16"
            bits = zeros(4*numel(symbols),1);
            re = real(symbols); im = imag(symbols);
            bits(1:4:end) = re >= 0;
            bits(2:4:end) = abs(re) <= 2;
            bits(3:4:end) = im >= 0;
            bits(4:4:end) = abs(im) <= 2;
    end
end