%% test_float_sim.m
% Floating-point BER of the OFDM receiver: ideal timing (AWGN), STF-based
% timing sync (AWGN) and STF sync over a 2-tap Rayleigh channel.
clear; clc; close all;
rng(42);

schemes  = {"QPSK", "QAM16"};
SNR_list = [0, 3, 6, 9, 12, 15]; 
D_delay  = 100;    
use_sync = true;   

delays = [0 1]; pdp = [0.9 0.1];
h_fixed = complex(zeros(2,1));
for ii = 1:2
    h_fixed(delays(ii)+1) = sqrt(pdp(ii)/2) * (randn + 1j*randn);
end

BER = struct();

for ss = 1:numel(schemes)
    scheme = schemes{ss};
    fprintf('\n=== %s ===\n', scheme);
    BER.(scheme).ideal_awgn = nan(size(SNR_list));
    BER.(scheme).sync_awgn  = nan(size(SNR_list));
    BER.(scheme).sync_2tap  = nan(size(SNR_list));

    for i = 1:numel(SNR_list)
        SNRdB = SNR_list(i);
        if SNRdB >= 15
            if scheme == "QPSK", Ns_data = 262144; else, Ns_data = 131072; end
        else
            if scheme == "QPSK", Ns_data = 24000; else, Ns_data = 2000; end
        end
        
        % Ns_data is Pure Data
        frame_awgn = generate_transmit_signal(SNRdB, scheme, D_delay, Ns_data, 1);
        
        % (A) IDEAL
        [~, bits_ideal, K_ideal, ~] = float_receiver( ...
            frame_awgn.y, frame_awgn.N, frame_awgn.N_cp, scheme, frame_awgn.sc, ...
            frame_awgn.X_ltf, frame_awgn.sigma2, use_sync, frame_awgn.true_ltf_start);
        
        if K_ideal > 0
             len = min(numel(bits_ideal), numel(frame_awgn.bits_tx));
             err = sum(bits_ideal(1:len) ~= frame_awgn.bits_tx(1:len));
             BER.(scheme).ideal_awgn(i) = err / len;
        end

        % (B) SYNC AWGN
        [d0a, bits_sync_a, Ka, ~] = float_receiver( ...
            frame_awgn.y, frame_awgn.N, frame_awgn.N_cp, scheme, frame_awgn.sc, ...
            frame_awgn.X_ltf, frame_awgn.sigma2, use_sync, [], ...
            false, SNRdB, 'AWGN');
            
        if Ka > 0
             len = min(numel(bits_sync_a), numel(frame_awgn.bits_tx));
             err = sum(bits_sync_a(1:len) ~= frame_awgn.bits_tx(1:len));
             BER.(scheme).sync_awgn(i) = err / len;
        else
             BER.(scheme).sync_awgn(i) = 0.5;
        end

        % (C) SYNC 2-TAP
        frame_2tap = generate_transmit_signal(SNRdB, scheme, D_delay, Ns_data, 2, h_fixed);
        
        [d0b, bits_sync_b, Kb, ~] = float_receiver( ...
            frame_2tap.y, frame_2tap.N, frame_2tap.N_cp, scheme, frame_2tap.sc, ...
            frame_2tap.X_ltf, frame_2tap.sigma2, use_sync, [], ...
            false, SNRdB, '2TAP');

        if Kb > 0
             len = min(numel(bits_sync_b), numel(frame_2tap.bits_tx));
             err = sum(bits_sync_b(1:len) ~= frame_2tap.bits_tx(1:len));
             BER.(scheme).sync_2tap(i) = err / len;
        else
             BER.(scheme).sync_2tap(i) = 0.5;
        end
        
        fprintf('SNR=%2d | Ideal=%.2e | AWGN=%.2e | 2tap=%.2e\n', ...
            SNRdB, BER.(scheme).ideal_awgn(i), BER.(scheme).sync_awgn(i), BER.(scheme).sync_2tap(i));
    end
end

% Plotting
figure;
subplot(1,2,1);
semilogy(SNR_list, max(BER.QPSK.ideal_awgn, 1e-7), 'k-o', 'LineWidth', 2); hold on;
semilogy(SNR_list, max(BER.QPSK.sync_awgn, 1e-7), 'b--x', 'LineWidth', 1.5);
semilogy(SNR_list, max(BER.QPSK.sync_2tap, 1e-7), 'r-^', 'LineWidth', 1.5);
grid on; ylim([1e-7 1]); title('QPSK Performance');
legend('Ideal', 'Sync AWGN', 'Sync 2-tap');

subplot(1,2,2);
semilogy(SNR_list, max(BER.QAM16.ideal_awgn, 1e-7), 'k-o', 'LineWidth', 2); hold on;
semilogy(SNR_list, max(BER.QAM16.sync_awgn, 1e-7), 'b--x', 'LineWidth', 1.5);
semilogy(SNR_list, max(BER.QAM16.sync_2tap, 1e-7), 'r-^', 'LineWidth', 1.5);
grid on; ylim([1e-7 1]); title('QAM16 Performance');
legend('Ideal', 'Sync AWGN', 'Sync 2-tap');