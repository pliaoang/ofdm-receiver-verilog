%% gen_vec_verilog_quick.m
% Generate quantized Q4.17 receiver input vectors and golden bits for the
% Verilog testbench: QPSK / 16-QAM, SNR = 0:3:15 dB, 100 data symbols,
% one fixed 2-tap Rayleigh channel. Output files go to ../vectors/.
clear; clc; close all;

% Fix the random seed for reproducibility
rng(42); 

%% ====== 1. Global Configuration ======
out_dir = [fullfile(fileparts(mfilename('fullpath')), '..', 'vectors') filesep];
if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

Q.WL = 21;
Q.FL = 17;
schemes = {'QPSK', 'QAM16'};
SNR_vec = 0:3:15;   % 0 to 15 dB in 3 dB steps
Ns_data = 100;    % number of OFDM data symbols
D_delay = 50;     % Delay pad zero

fprintf("Output folder = %s\n", out_dir);
fprintf("Config: WL=%d, FL=%d, Ns_data=%d\n", Q.WL, Q.FL, Ns_data);

%% ====== 2. Channel Generation (Fixed for all SNRs) ======
delays = [0 1];
pdp    = [0.9 0.1]; 
Lh = max(delays) + 1;
h_fixed = complex(zeros(Lh,1));
for ii = 1:numel(pdp)
    h_fixed(delays(ii)+1) = sqrt(pdp(ii)/2) * (randn + 1j*randn);
end
h_fixed = h_fixed / norm(h_fixed); % norm

fprintf("Channel generated (Fixed):\n");
disp(h_fixed);

%% ====== 3. Generate LTF Reference (Standard Unit Power) ======
generate_ltf_hex(Q, out_dir);

%% ====== 4. Main Loop: Scheme -> SNR ======
for si = 1:length(schemes)
    scheme = schemes{si};
    fprintf("\n============ PROCESSING SCHEME: %s ============\n", scheme);
    
    for SNR_idx = 1:length(SNR_vec)
        current_snr = SNR_vec(SNR_idx);

        generate_tx_hex_core(scheme, Ns_data, D_delay, current_snr, h_fixed, Q, out_dir);
        
        fprintf("   ... Generated SNR %d dB\n", current_snr);
    end
end

fprintf("\n=== ALL HEX FILES GENERATED SUCCESSFULLY ===\n");

%%  CORE FUNCTIONS
function generate_tx_hex_core(scheme, Ns_data, D, SNRdB, h_channel, Q, out_dir)
    % 1. Generate the floating-point received signal (2-tap channel)
    frame = generate_transmit_signal(SNRdB, scheme, D, Ns_data, 2, h_channel);
    
    % 2. Quantize the input signal
    % Scale factor
    scale = (2^Q.FL);
    
    % Quantization (round to nearest)
    y_re = round(real(frame.y) * scale);
    y_im = round(imag(frame.y) * scale);
    
    % Saturation
    max_val =  2^(Q.WL-1) - 1;
    min_val = -2^(Q.WL-1);
    y_re = min(max(y_re, min_val), max_val);
    y_im = min(max(y_im, min_val), max_val);
    
    % 2's Complement for Hex
    word_re = y_re; word_re(word_re < 0) = word_re(word_re < 0) + 2^Q.WL;
    word_im = y_im; word_im(word_im < 0) = word_im(word_im < 0) + 2^Q.WL;
    
    % Write hex files
    hex_digits = ceil(Q.WL/4);
    hex_fmt = ['%0', num2str(hex_digits), 'X\n']; 
    
    file_re = sprintf('%sofdm_in_re_%s_Ns%d_SNR%02d.hex', out_dir, scheme, Ns_data, SNRdB);
    file_im = sprintf('%sofdm_in_im_%s_Ns%d_SNR%02d.hex', out_dir, scheme, Ns_data, SNRdB);
    
    fid_re = fopen(file_re, 'w'); fprintf(fid_re, hex_fmt, word_re); fclose(fid_re);
    fid_im = fopen(file_im, 'w'); fprintf(fid_im, hex_fmt, word_im); fclose(fid_im);
    
    % 3. Golden Bits Generation
    bps = frame.bps; 
    bits = frame.bits_tx; 
    
    switch bps
        case 2 % QPSK
            % 2 bits per symbol -> 0~3 Hex
            val = bits(1:2:end)*2 + bits(2:2:end); 
        case 4 % QAM16
            % 4 bits per symbol -> 0~F Hex
            val = bits(1:4:end)*8 + bits(2:4:end)*4 + bits(3:4:end)*2 + bits(4:4:end);
    end
    
    file_bits = sprintf('%sofdm_gold_bits_%s_Ns%d_SNR%02d.hex', out_dir, scheme, Ns_data, SNRdB);
    fid_b = fopen(file_bits, 'w');
    fprintf(fid_b, '%1X\n', val);
    fclose(fid_b);
end

function generate_ltf_hex(Q, out_dir)
    % Frequency-domain LTF reference (+/-1) used for channel estimation
    dummy_frame = generate_transmit_signal(100, 'QPSK', 10, 1); 
    X_ltf = dummy_frame.X_ltf; 
    
    scale = 2^Q.FL; % Unit Power
    X_ltf_fix_re = round(real(X_ltf) * scale); 
    X_ltf_fix_im = round(imag(X_ltf) * scale); 
    
    max_val =  2^(Q.WL-1) - 1;
    min_val = -2^(Q.WL-1);
    X_ltf_fix_re = min(max(X_ltf_fix_re, min_val), max_val);
    X_ltf_fix_im = min(max(X_ltf_fix_im, min_val), max_val);
    
    word_re = X_ltf_fix_re; word_re(word_re < 0) = word_re(word_re < 0) + 2^Q.WL;
    word_im = X_ltf_fix_im; word_im(word_im < 0) = word_im(word_im < 0) + 2^Q.WL;
    
    hex_digits = ceil(Q.WL/4);
    hex_fmt = ['%0', num2str(hex_digits), 'X\n'];
    
    fid_re = fopen([out_dir 'ltf_ref_re.hex'], 'w'); fprintf(fid_re, hex_fmt, word_re); fclose(fid_re);
    fid_im = fopen([out_dir 'ltf_ref_im.hex'], 'w'); fprintf(fid_im, hex_fmt, word_im); fclose(fid_im);
end