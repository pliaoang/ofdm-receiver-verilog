%% test_verilog_sim.m
% Plot MATLAB (ideal / float / fixed-point) BER against the Verilog RTL BER
% reported in the original course report (results/*_verilog.txt).
clear; clc; 
% close all;

% SNR points
SNR_list = [0, 3, 6, 9, 12, 15]; 

% --- 1. Load Data ---
results_dir = fullfile(fileparts(mfilename('fullpath')), '..', 'results');
f_qpsk_m = fullfile(results_dir, 'qpsk_matlab.txt');
f_qam_m  = fullfile(results_dir, 'qam_matlab.txt');
f_qpsk_v = fullfile(results_dir, 'qpsk_verilog.txt');
f_qam_v  = fullfile(results_dir, 'qam_verilog.txt');

% MATLAB baseline from test_fixpoint_sim.m (Col1: Ideal, Col2: Float, Col3: Fixed)
if exist(f_qpsk_m, 'file') && exist(f_qam_m, 'file')
    qpsk_matlab_data = load(f_qpsk_m);
    qam_matlab_data  = load(f_qam_m);
else
    error('Run test_fixpoint_sim.m first to create qpsk_matlab.txt and qam_matlab.txt');
end

% BER reported by the Verilog testbench (one value per SNR point)
if exist(f_qpsk_v, 'file') && exist(f_qam_v, 'file')
    qpsk_verilog_ber = load(f_qpsk_v);
    qam_verilog_ber  = load(f_qam_v);
else
    error('qpsk_verilog.txt or qam_verilog.txt not found in %s', results_dir);
end

len_qpsk = min(length(SNR_list), length(qpsk_verilog_ber));
len_qam  = min(length(SNR_list), length(qam_verilog_ber));

% --- 2. Plotting ---
figure('Position', [200, 200, 1200, 500], 'Name', 'Matlab vs Verilog Verification');

% === Subplot 1: QPSK Comparison ===
subplot(1, 2, 1);
% Matlab Lines
semilogy(SNR_list, qpsk_matlab_data(:,1), 'k-o', 'LineWidth', 2, 'DisplayName', 'Ideal AWGN'); hold on;
semilogy(SNR_list, qpsk_matlab_data(:,2), 'b--x', 'LineWidth', 1.5, 'DisplayName', 'Float 2-Tap (Matlab)');
semilogy(SNR_list, qpsk_matlab_data(:,3), 'g-^', 'LineWidth', 1.5, 'DisplayName', 'Fix Q4.11 (Matlab)');

% Verilog Line
semilogy(SNR_list(1:len_qpsk), qpsk_verilog_ber(1:len_qpsk), 'r-s', ...
    'LineWidth', 2, 'MarkerFaceColor', 'r', 'DisplayName', 'Verilog Sim');

grid on; 
xlabel('SNR (dB)'); ylabel('BER');
title('QPSK: Matlab vs Verilog');
legend('Location', 'southwest');
ylim([1e-5 1]);

% === Subplot 2: QAM Comparison ===
subplot(1, 2, 2);
% Matlab Lines
semilogy(SNR_list, qam_matlab_data(:,1), 'k-o', 'LineWidth', 2, 'DisplayName', 'Ideal AWGN'); hold on;
semilogy(SNR_list, qam_matlab_data(:,2), 'b--x', 'LineWidth', 1.5, 'DisplayName', 'Float 2-Tap (Matlab)');
semilogy(SNR_list, qam_matlab_data(:,3), 'g-^', 'LineWidth', 1.5, 'DisplayName', 'Fix Q4.17 (Matlab)');

% Verilog Line
semilogy(SNR_list(1:len_qam), qam_verilog_ber(1:len_qam), 'r-s', ...
    'LineWidth', 2, 'MarkerFaceColor', 'r', 'DisplayName', 'Verilog Sim');

grid on; 
xlabel('SNR (dB)'); ylabel('BER');
title('QAM16: Matlab vs Verilog');
legend('Location', 'southwest');
ylim([1e-3 1]);

fprintf('Plotting complete.\n');