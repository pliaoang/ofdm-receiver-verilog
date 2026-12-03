%% gen_rom_content.m
% Print the case items of rtl/rom_ltf_ref.v from the LTF reference hex file
% written by gen_vec_verilog_quick.m.
filename = fullfile(fileparts(mfilename('fullpath')), '..', 'vectors', 'ltf_ref_re.hex');

if ~isfile(filename)
    error('LTF hex file not found: %s (run gen_vec_verilog_quick.m first)', filename);
end

fileID = fopen(filename, 'r');
hex_vals = textscan(fileID, '%s');
fclose(fileID);
vals = hex_vals{1};

fprintf('=== Paste the following lines into the case statement of rom_ltf_ref.v ===\n\n');

for i = 1:length(vals)
    % Output format: 6'd0: data = 21'h123456;
    fprintf('            6''d%d: data = 21''h%s;\n', i-1, vals{i});
end

fprintf('\n=== End ===\n');