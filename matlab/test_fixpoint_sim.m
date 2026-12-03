%% test_fixpoint_sim.m
% Fixed-point word-length sweep: BER of the fixed-point receiver vs. the
% floating-point receiver over a 2-tap Rayleigh channel.
% Saves ../results/qpsk_matlab.txt and ../results/qam_matlab.txt
% (columns: Ideal AWGN, Float 2-tap, Fixed 2-tap).
clear; clc; 
% close all;
rng(42);

SNR_list = [0, 3, 6, 9, 12, 15]; 
Config.QPSK.IWL = 4; Config.QPSK.FWL_list = [8, 9, 10, 11];
Config.QAM16.IWL = 4; Config.QAM16.FWL_list = [14, 15, 16, 17];

D_delay = 50;
delays = [0 1]; pdp = [0.9 0.1]; 
h_random = complex(zeros(2,1));
for ii = 1:2
    h_random(delays(ii)+1) = sqrt(pdp(ii)/2) * (randn + 1j*randn);
end
h_random = h_random / norm(h_random);

schemes = fieldnames(Config);
BER_Data = struct();

for ss = 1:numel(schemes)
    scheme = schemes{ss};
    current_IWL = Config.(scheme).IWL;
    current_FWL_list = Config.(scheme).FWL_list;
    fprintf('\nSimulating %s...\n', scheme);
    
    BER_Data.(scheme).ideal = zeros(size(SNR_list));
    BER_Data.(scheme).float = zeros(size(SNR_list));
    BER_Data.(scheme).fix   = zeros(length(SNR_list), length(current_FWL_list));
    
    for i = 1:numel(SNR_list)
        SNRdB = SNR_list(i);
        if strcmp(scheme, 'QPSK'), Ns_data = 2000; else, Ns_data = 2000; end
        
        % --- 1. Ideal AWGN ---
        frame_awgn = generate_transmit_signal(SNRdB, scheme, D_delay, Ns_data, 1);
        [~, bits_ideal, Ki] = float_receiver(frame_awgn.y, frame_awgn.N, ...
            frame_awgn.N_cp, scheme, frame_awgn.sc, frame_awgn.X_ltf, ...
            frame_awgn.sigma2, true, frame_awgn.true_ltf_start);
            
        if Ki > 0
            len = min(numel(bits_ideal), numel(frame_awgn.bits_tx));
            err = sum(bits_ideal(1:len) ~= frame_awgn.bits_tx(1:len));
            BER_Data.(scheme).ideal(i) = err / len;
        end
        
        % --- 2. 2-Tap Channel ---
        frame_2tap = generate_transmit_signal(SNRdB, scheme, D_delay, Ns_data, 2, h_random);
        
        % --- 3. Float Receiver ---
        [~, bits_fl, Kf] = float_receiver(frame_2tap.y, frame_2tap.N, ...
            frame_2tap.N_cp, scheme, frame_2tap.sc, frame_2tap.X_ltf, ...
            frame_2tap.sigma2, true, []); 
            
        if Kf > 0
            len = min(numel(bits_fl), numel(frame_2tap.bits_tx));
            err = sum(bits_fl(1:len) ~= frame_2tap.bits_tx(1:len));
            BER_Data.(scheme).float(i) = err / len;
        else
            BER_Data.(scheme).float(i) = 0.5;
        end
        
        % --- 4. Fixpoint Receiver ---
        for f_idx = 1:length(current_FWL_list)
            this_FWL = current_FWL_list(f_idx);
            this_WL  = current_IWL + this_FWL;
            
            [~, bits_fx, Kx] = fixpoint_receiver(frame_2tap.y, frame_2tap.N, ...
                frame_2tap.N_cp, scheme, frame_2tap.sc, frame_2tap.X_ltf, ...
                this_WL, this_FWL, true, frame_2tap.true_ltf_start);
            
            if Kx > 0
                len = min(numel(bits_fx), numel(frame_2tap.bits_tx));
                err = sum(bits_fx(1:len) ~= frame_2tap.bits_tx(1:len));
                BER_Data.(scheme).fix(i, f_idx) = err / len;
            else
                BER_Data.(scheme).fix(i, f_idx) = 0.5;
            end
        end
        fprintf('SNR=%2d | Ideal=%.4f | Float=%.4f | Fix=%.4f\n', ...
            SNRdB, BER_Data.(scheme).ideal(i), BER_Data.(scheme).float(i), ...
            BER_Data.(scheme).fix(i, end));
    end
end

%% --- Export Data for Comparison ---
% 1. QPSK Export (Ideal, Float, Fix Q4.11)
% FWL=11 is the 4th element in [8,9,10,11]
idx_qpsk_11 = 4; 
qpsk_export_data = [BER_Data.QPSK.ideal(:), BER_Data.QPSK.float(:), BER_Data.QPSK.fix(:, idx_qpsk_11)];
results_dir = fullfile(fileparts(mfilename('fullpath')), '..', 'results');
save(fullfile(results_dir, 'qpsk_matlab.txt'), 'qpsk_export_data', '-ascii', '-double');
fprintf('\nSaved qpsk_matlab.txt (Rows: SNR, Cols: Ideal, Float, Q4.11)\n');

% 2. QAM16 Export (Ideal, Float, Fix Q4.17)
% FWL=17 is the 4th element in [14,15,16,17]
idx_qam_17 = 4;
qam_export_data = [BER_Data.QAM16.ideal(:), BER_Data.QAM16.float(:), BER_Data.QAM16.fix(:, idx_qam_17)];
save(fullfile(results_dir, 'qam_matlab.txt'), 'qam_export_data', '-ascii', '-double');
fprintf('Saved qam_matlab.txt  (Rows: SNR, Cols: Ideal, Float, Q4.17)\n');

%% --- Plotting (Original) ---
figure('Position', [100, 100, 1200, 500]);
% === Subplot 1: QPSK ===
subplot(1,2,1);
scheme = 'QPSK';
current_FWL_list = Config.(scheme).FWL_list;
current_IWL      = Config.(scheme).IWL;
colors = lines(length(current_FWL_list));
% 1. Baselines
semilogy(SNR_list, max(BER_Data.(scheme).ideal, 1e-7), 'k-o', 'LineWidth', 2, 'DisplayName', 'Ideal AWGN'); hold on;
semilogy(SNR_list, max(BER_Data.(scheme).float, 1e-7), 'k--x', 'LineWidth', 1.5, 'DisplayName', 'Float 2-Tap (ZF)');
% 2. Fixpoint Lines
for f = 1:length(current_FWL_list)
    fwl_val = current_FWL_list(f);
    legend_str = sprintf('Fix FWL=%d (Q%d.%d)', fwl_val, current_IWL, fwl_val);
    semilogy(SNR_list, max(BER_Data.(scheme).fix(:, f), 1e-7), ...
        '-^', 'Color', colors(f,:), 'LineWidth', 1.5, 'DisplayName', legend_str);
end
grid on; xlabel('SNR (dB)'); ylabel('BER');
title(sprintf('QPSK Performance (Fixed IWL=%d)', current_IWL));
legend('Location', 'southwest');
ylim([1e-5 1]);

% === Subplot 2: QAM16 ===
subplot(1,2,2);
scheme = 'QAM16';
current_FWL_list = Config.(scheme).FWL_list;
current_IWL      = Config.(scheme).IWL;
colors = lines(length(current_FWL_list));
% 1. Baselines
semilogy(SNR_list, max(BER_Data.(scheme).ideal, 1e-7), 'k-o', 'LineWidth', 2, 'DisplayName', 'Ideal AWGN'); hold on;
semilogy(SNR_list, max(BER_Data.(scheme).float, 1e-7), 'k--x', 'LineWidth', 1.5, 'DisplayName', 'Float 2-Tap (ZF)');
% 2. Fixpoint Lines
for f = 1:length(current_FWL_list)
    fwl_val = current_FWL_list(f);
    legend_str = sprintf('Fix FWL=%d (Q%d.%d)', fwl_val, current_IWL, fwl_val);
    semilogy(SNR_list, max(BER_Data.(scheme).fix(:, f), 1e-7), ...
        '-^', 'Color', colors(f,:), 'LineWidth', 1.5, 'DisplayName', legend_str);
end
grid on; xlabel('SNR (dB)'); ylabel('BER');
title(sprintf('QAM16 Performance (Fixed IWL=%d)', current_IWL));
legend('Location', 'southwest');
ylim([1e-2 1]);