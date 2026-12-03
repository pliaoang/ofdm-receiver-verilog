%% gen_rom_content.m
filename = './tx_matlab_quick/ltf_ref_re.hex';

if ~isfile(filename)
    error('HEX file not found, please check the path');
end

fileID = fopen(filename, 'r');
hex_vals = textscan(fileID, '%s');
fclose(fileID);
vals = hex_vals{1};

fprintf('=== Paste the following into the case statement of rom_ltf_ref.v ===\n\n');

for i = 1:length(vals)
    % Output format: 6'd0: data = 21'h123456;
    fprintf('            6''d%d: data = 21''h%s;\n', i-1, vals{i});
end

fprintf('\n=== End ===\n');