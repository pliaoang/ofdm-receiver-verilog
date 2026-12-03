function frame = generate_transmit_signal(SNRdB, scheme, D, Ns_data, CHANNEL_CASE, h_in)
% generate_transmit_signal
%
% Parameters:
%   Ns_data      : Number of DATA symbols (excluding STF/LTF)
%   CHANNEL_CASE : 1=AWGN, 2=Multipath
%
% Frame Structure:
%   [ Delay (D) | STF (64) | CP(16)+LTF(64) | CP(16)+Data(64) ... ]

    if nargin < 5, CHANNEL_CASE = 1; end
    if nargin < 6, h_in = []; end

    N = 64;
    N_cp = 16; 
    symbol_len = N + N_cp;

    [bps, sc] = modem_params(scheme);
    
    % --- 1. Generate Bit Stream for DATA ONLY ---
    Nb = Ns_data * N * bps;
    bits_tx = randi([0 1], Nb, 1);

    % --- 2. Preamble Generation ---
    
    % A. Short Preamble (STF) - Time Domain
    % Structure: 16 samples repeated 4 times = 64 samples
    L_sec = 16;
    raw_seq = sign(randn(L_sec, 1)) + 1j*sign(randn(L_sec, 1));
    raw_seq = raw_seq / mean(abs(raw_seq)); 
    x_stf = repmat(raw_seq, 4, 1); % Length 64

    % B. Long Preamble (LTF) - Freq Domain -> Time Domain
    % Structure: CP(16) + LTF(64) = 80 samples
    X_ltf = generate_ltf_freq(N); % Frequency domain (+/- 1)
    x_ltf_body = ifft_cooley_tukey(X_ltf);
    x_ltf_cp   = x_ltf_body(end-N_cp+1:end);
    x_ltf_sym  = [x_ltf_cp; x_ltf_body]; % Length 80

    % --- 3. Data Symbol Generation ---
    % Map bits to symbols
    X_data_grid = reshape(modem_map(bits_tx, scheme, sc), [N, Ns_data]);
    
    % IFFT & CP
    x_data_time = zeros(symbol_len * Ns_data, 1);
    
    for s = 1:Ns_data
        % IFFT
        sym_body = ifft_cooley_tukey(X_data_grid(:, s));
        % Add CP
        sym_cp   = sym_body(end-N_cp+1:end);
        
        % Fill into vector
        start_idx = (s-1)*symbol_len;
        x_data_time(start_idx+1 : start_idx+symbol_len) = [sym_cp; sym_body];
    end

    % --- 4. Frame Concatenation ---
    % [Delay | STF | LTF | Data]
    x_in = [zeros(D,1); x_stf; x_ltf_sym; x_data_time];

    % --- 5. Channel & Noise ---
    switch CHANNEL_CASE
        case 1 % AWGN Only
            h = 1;
            y_noiseless = x_in;
        case 2 % Multipath
            delays = [0 1];
            pdp    = [0.99 0.01]; 
            Lh = max(delays) + 1;
            if ~isempty(h_in)
                h = h_in(:);
            else
                h = complex(zeros(Lh,1));
                for ii = 1:numel(pdp)
                    h(delays(ii)+1) = sqrt(pdp(ii)/2) * (randn + 1j*randn);
                end
            end
            y_full = conv(x_in, h, 'full');
            y_noiseless = y_full(1:length(x_in));
    end

    % Calculate Power ONLY on active signal (skip delay)
    active_part = y_noiseless(D+1:end); 
    Ps = mean(abs(active_part).^2);
    
    sigma2 = Ps / (10^(double(SNRdB)/10));
    w = sqrt(sigma2/2) * (randn(size(y_noiseless)) + 1j*randn(size(y_noiseless)));
    y = y_noiseless + w;

    % --- 6. Pack Output ---
    frame.N = N; 
    frame.N_cp = N_cp; 
    frame.Ns_data = Ns_data; % Explicit naming
    
    frame.bits_tx = bits_tx; % Contains ONLY Data bits
    frame.X_ltf = X_ltf;     % Ref for Channel Est
    frame.sc = sc; 
    frame.y = y; 
    frame.sigma2 = sigma2;
    frame.bps = bps;
    
    % Timing References (1-based index)
    % Start of STF: D + 1
    % Start of LTF (CP): D + 64 + 1
    % Start of Data (Symbol 0 CP): D + 64 + 80 + 1
    frame.true_ltf_start  = D + 64 + 1; 
    frame.true_data_start = D + 64 + 80 + 1;
end

% --- Helpers ---
function X = generate_ltf_freq(N)
    s = rng; 
    rng(999); 
    X = sign(randn(N, 1));
    rng(s); 
end

function [bps, sc] = modem_params(scheme)
    switch upper(scheme)
        case 'QPSK',  bps=2; sc=1/sqrt(2);
        case 'QAM16', bps=4; sc=1/sqrt(10);
    end
end

function symbols = modem_map(bits, scheme, sc)
    scheme = upper(string(scheme));
    K = numel(bits);
    switch scheme
        case "QPSK"
            bps = 2; Ns = K/bps; symbols = zeros(Ns,1);
            for k=1:Ns
                b = bits(2*k-1:2*k);
                if b(1)==0, I=1; else, I=-1; end
                if b(2)==0, Q=1; else, Q=-1; end
                symbols(k) = sc * complex(I, Q);
            end
        case "QAM16"
            bps=4; Ns = K/bps; symbols = zeros(Ns,1);
            for k=1:Ns
                b = bits(4*k-3:4*k);
                I = qam_gray_map(b(1), b(2));
                Q = qam_gray_map(b(3), b(4)); 
                symbols(k) = sc * complex(I, Q);
            end
    end
end

function v = qam_gray_map(b1, b0)
    if b1==0 && b0==0, v=-3;
    elseif b1==0 && b0==1, v=-1;
    elseif b1==1 && b0==1, v=1;
    else, v=3;
    end
end

function x = ifft_cooley_tukey(X)
    N = length(X);
    x = conj(fft_cooley_tukey(conj(X))) / N;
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