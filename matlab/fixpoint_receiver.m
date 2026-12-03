function [d0, bits_out, K] = fixpoint_receiver(y, N, N_cp, scheme, sc, Xp_tx, ...
                                               WL, FL, use_sync, d0_override)
    % fixpoint_receiver  Bit-true-style fixed-point model of the OFDM receiver.
    %   Signed fixed point with WL total bits and FL fractional bits:
    %   ADC quantization -> timing (or d0_override) -> CP removal ->
    %   64-pt radix-2 FFT -> LS channel estimate from the LTF ->
    %   ZF equalization -> hard-decision demapping.
    
    if nargin < 9, use_sync = true; end
    if nargin < 10, d0_override = []; end

    % --- 0. Fixed-point format ---
    scale = 2^FL;
    MAX_VAL = 2^(WL-1) - 1;
    MIN_VAL = -2^(WL-1);

    % --- 1. ADC Quantization ---
    y_re = round(real(y) * scale);
    y_im = round(imag(y) * scale);
    y_re = max(min(y_re, MAX_VAL), MIN_VAL);
    y_im = max(min(y_im, MAX_VAL), MIN_VAL);
    
    L = length(y_re);
    symbol_len = N + N_cp;
    
    Xp_re = round(real(Xp_tx) * scale);
    Xp_im = round(imag(Xp_tx) * scale);
    Xp_re = max(min(Xp_re, MAX_VAL), MIN_VAL);
    Xp_im = max(min(Xp_im, MAX_VAL), MIN_VAL);

    % --- 2. Timing Sync ---
    if ~isempty(d0_override)
        d0 = d0_override;
    elseif ~use_sync
        d0 = 100 + 64 + 1; 
    else
        d0 = sync_fix_simple(y_re, y_im, L, FL);
        d0 = d0 - 4; 
    end
    
    if d0 < 1, d0 = 1; end
    if d0 + symbol_len > L
        K = 0; bits_out = []; return; 
    end

    % --- 3. Slicing ---
    K = floor((L - d0 + 1) / symbol_len);
    if K < 2, bits_out = []; return; end
    
    bits_all = [];
    
    X_all_re = []; 
    X_all_im = [];

    % --- Loop over Symbols ---
    for s = 1:K
        idx_start = d0 + (s-1)*symbol_len + N_cp;
        idx_range = idx_start : idx_start + N - 1;
        
        if idx_range(end) > L, break; end
        
        ys_re = y_re(idx_range);
        ys_im = y_im(idx_range);
        
        [Y_re, Y_im] = fft_fix_radix2(ys_re, ys_im, N, FL);
        
        if s == 1
            Y_ltf_re = Y_re;
            Y_ltf_im = Y_im;
            [H_est_re, H_est_im] = complex_mul_fix(Y_ltf_re, Y_ltf_im, ...
                                                   Xp_re, -Xp_im, FL);
        else
            Y_data_re = Y_re;
            Y_data_im = Y_im;
            
            % ZF EQ
            [Num_re, Num_im] = complex_mul_fix(Y_data_re, Y_data_im, ...
                                               H_est_re, -H_est_im, FL);
                                           
            Den = double(H_est_re).^2 + double(H_est_im).^2;
            Den(Den < 1) = 1; 
            
            % scale_factor = 2^FL;
            scale_factor = 2^(2*FL); 
            X_eq_re = floor( (double(Num_re) * scale_factor) ./ Den );
            X_eq_im = floor( (double(Num_im) * scale_factor) ./ Den );
            
            % Saturation
            X_eq_re = max(min(X_eq_re, MAX_VAL), MIN_VAL);
            X_eq_im = max(min(X_eq_im, MAX_VAL), MIN_VAL);
            
            % Demap
            b_sym = demap_fix(X_eq_re, X_eq_im, scheme, scale, sc);
            bits_all = [bits_all; b_sym];
            
            if s < 50 
                X_all_re = [X_all_re; X_eq_re];
                X_all_im = [X_all_im; X_eq_im];
            end
        end
    end
    
    % --- Debug: Plot Constellation for high SNR ---
    if WL > 40 && ~isempty(X_all_re)
        debug_syms = double(X_all_re)/scale + 1j*double(X_all_im)/scale;
   
        figure(99); clf;
        plot(debug_syms, 'b.'); hold on;
        
        ref_grid = [-3 -1 1 3] * sc;
        [gI, gQ] = meshgrid(ref_grid, ref_grid);
        plot(gI(:) + 1j*gQ(:), 'ro', 'LineWidth', 2, 'MarkerSize', 10);
        
        boundary = 2 * sc;
        xline([boundary, -boundary], 'k--');
        yline([boundary, -boundary], 'k--');
        
        title(sprintf('Fixpoint Constellation (WL=%d, Scheme=%s)', WL, scheme));
        grid on; axis square;
        xlim([-1.8 1.8]); ylim([-1.8 1.8]);
        drawnow;
    end
    
    bits_out = bits_all;
end

%% Helper Functions
function [out_re, out_im] = complex_mul_fix(ar, ai, br, bi, FL)
    p1 = double(ar) .* double(br);
    p2 = double(ai) .* double(bi);
    p3 = double(ar) .* double(bi);
    p4 = double(ai) .* double(br);
    out_re = floor((p1 - p2) / 2^FL);
    out_im = floor((p3 + p4) / 2^FL);
end

function [X_re, X_im] = fft_fix_radix2(x_re, x_im, N, FL)
    x_re = bitrevorder(x_re);
    x_im = bitrevorder(x_im);
    angles = (0:N/2-1) * (-2*pi/N);
    W_re = floor(cos(angles) * 2^FL);
    W_im = floor(sin(angles) * 2^FL);
    n_stages = log2(N);
    curr_re = double(x_re);
    curr_im = double(x_im);
    for s = 1:n_stages
        m = 2^s; m2 = m/2;
        curr_re = floor(curr_re / 2);
        curr_im = floor(curr_im / 2);
        for k = 1:m:N
            for j = 0:m2-1
                idx_a = k + j;
                idx_b = k + j + m2;
                tw_idx = j * (N/m) + 1;
                wr = W_re(tw_idx); wi = W_im(tw_idx);
                br = curr_re(idx_b); bi = curr_im(idx_b);
                tr = floor((wr*br - wi*bi) / 2^FL);
                ti = floor((wr*bi + wi*br) / 2^FL);
                ar = curr_re(idx_a); ai = curr_im(idx_a);
                curr_re(idx_a) = ar + tr;
                curr_im(idx_a) = ai + ti;
                curr_re(idx_b) = ar - tr;
                curr_im(idx_b) = ai - ti;
            end
        end
    end
    X_re = curr_re; X_im = curr_im;
end

function d0 = sync_fix_simple(y_re, y_im, L, FL)
    pwr = double(y_re).^2 + double(y_im).^2;
    pwr = floor(pwr / 2^FL); 
    win = 64; 
    eng = conv(pwr, ones(win,1), 'valid');
    threshold = max(eng) * 0.5;
    idx = find(eng > threshold, 1);
    if isempty(idx), idx=1; end
    d0 = idx + 16; 
end

function bits = demap_fix(Yr, Yi, scheme, scale, sc)
    threshold = floor(2 * sc * scale); 
    scheme = upper(string(scheme));
    M = length(Yr);
    if scheme == "QPSK"
        bits = zeros(2*M, 1);
        bits(1:2:end) = (Yr < 0);
        bits(2:2:end) = (Yi < 0);
    elseif scheme == "QAM16"
        bits = zeros(4*M, 1);
        bits(1:4:end) = (Yr >= 0);
        bits(2:4:end) = (abs(Yr) <= threshold);
        bits(3:4:end) = (Yi >= 0);
        bits(4:4:end) = (abs(Yi) <= threshold);
    end
end