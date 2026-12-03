%% test_verilog_sim.m
clear; clc; 
% close all;

% Parameters
SNR_list = [0, 3, 6, 9, 12, 15]; 

% --- 1. Load Data ---
% Load the MATLAB baseline (Col1: Ideal, Col2: Float, Col3: Fixed)
if exist('qpsk_matlab.txt', 'file') && exist('qam_matlab.txt', 'file')
    qpsk_matlab_data = load('qpsk_matlab.txt');
    qam_matlab_data  = load('qam_matlab.txt');
else
    error('Run baseline_compare.m first to generate qpsk_matlab.txt and qam_matlab.txt');
end

% Load the BER results from the Verilog simulation
if exist('qpsk_verilog.txt', 'file') && exist('qam_verilog.txt', 'file')
    qpsk_verilog_ber = load('qpsk_verilog.txt');
    qam_verilog_ber  = load('qam_verilog.txt');
else
    error('qpsk_verilog.txt or qam_verilog.txt not found, please check the path.');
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