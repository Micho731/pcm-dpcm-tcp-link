%% Tests for the PCM / DPCM codec and packet format
% Checks round trips, compares measured quality against theory, and saves the
% figures in ../media. Runs in MATLAB or GNU Octave, no toolboxes.
% From the tests folder: run_tests

clear; clc; close all;
here = fileparts(mfilename('fullpath')); if isempty(here), here = pwd; end
addpath(fullfile(here, '..', 'src'));
media = fullfile(here, '..', 'media');
[sine, speech, img, fs, texture] = test_signals();
fails = 0;
check = @(ok, msg) fprintf('%s  %s\n', ifelse(ok, 'PASS', 'FAIL'), msg);

%% 1. Round trip through the packet for every method, quantizer and n
modes = {'uniform', 'lloydmax', 'mulaw'};
methodNames = {'PCM', 'DPCM'};
worst = 0;
for mi = 1:2
    for qi = 1:3
        for n = [1 3 8]
            enc = encode_signal(speech(1:4000), methodNames{mi}, modes{qi}, n, 3);
            info = struct('source', 2, 'method', mi, 'mode', qi, 'n', n, 'fs', fs, 'rows', 0, 'cols', 0);
            pk = build_packet(info, enc);
            [inf2, idx, cb, a, x0, st] = parse_packet(pk);
            xr = decode_signal(idx, cb, a, x0);
            ok = strcmp(st, 'ok') && isequal(idx, enc.idx) && max(abs(xr - enc.xr)) < 1e-9 ...
                 && inf2.n == n && inf2.method == mi && inf2.mode == qi && inf2.fs == fs;
            worst = max(worst, max(abs(xr - enc.xr)));
            if ~ok, fails = fails + 1; end
        end
    end
end
check(fails == 0, sprintf('18 encode -> packet -> decode round trips match the encoder exactly (max diff %.1e)', worst));

%% 2. Packet integrity
enc = encode_signal(sine, 'PCM', 'uniform', 4, 0);
info = struct('source', 1, 'method', 1, 'mode', 1, 'n', 4, 'fs', fs, 'rows', 0, 'cols', 0);
pk = build_packet(info, enc);
[~, ~, ~, ~, ~, st1] = parse_packet(pk(1:end-1));
bad = pk; bad(500) = bitxor(bad(500), uint8(4));
[~, ~, ~, ~, ~, st2] = parse_packet(bad);
buf = uint8([]); cuts = sort(randperm(numel(pk)-1, 6)); prev = 0; st3 = '';
for c = [cuts numel(pk)]                       % packet arriving in 7 TCP chunks
    buf = [buf, pk(prev+1:c)]; prev = c;
    [~, idx3, ~, ~, ~, st3] = parse_packet(buf);
end
ok = strcmp(st1, 'incomplete') && strcmp(st2, 'checksum mismatch') && strcmp(st3, 'ok') && isequal(idx3, enc.idx);
fails = fails + ~ok;
check(ok, 'truncated packet -> incomplete; one flipped bit -> checksum mismatch; 7 chunks reassemble');
fprintf('      2 s sine at 8 kHz, n = 4: packet %d bytes vs %d bytes as 16-bit raw (%.1fx smaller)\n', ...
        numel(pk), 2*numel(sine), 2*numel(sine)/numel(pk));

%% 3. Uniform PCM on a full-scale sine follows SQNR = 6.02 n + 1.76 dB
nn = 1:8; sq = zeros(3, 8);
for qi = 1:3
    for n = nn
        e = encode_signal(sine, 'PCM', modes{qi}, n, 0);
        sq(qi, n) = quality(sine, e.xr);
    end
end
dev = max(abs(sq(1, 2:8) - (6.02*(2:8) + 1.76)));
ok = dev < 1.5; fails = fails + ~ok;
check(ok, sprintf('uniform PCM SQNR within %.2f dB of 6.02n + 1.76 for n = 2..8', dev));
fprintf('      sine, n = 1..8  uniform %s\n                      Lloyd-Max %s\n                      mu-law %s\n', ...
        mat2str(round(10*sq(1,:))/10), mat2str(round(10*sq(2,:))/10), mat2str(round(10*sq(3,:))/10));

figure('Position', [100 100 720 430]);
plot(nn, 6.02*nn + 1.76, 'k--', nn, sq(1,:), 'o-', nn, sq(2,:), 's-', nn, sq(3,:), '^-', 'LineWidth', 1.3);
grid on; box on; xlabel('Bits per sample n'); ylabel('SQNR (dB)');
title('PCM of a full-scale sine');
legend('theory 6.02n + 1.76', 'uniform', 'Lloyd-Max', '\mu-law', 'Location', 'northwest');
saveas(gcf, fullfile(media, 'sqnr_sine_pcm.png'));

%% 4. Speech-like signal: DPCM vs PCM
nn = 2:8; r = zeros(4, numel(nn)); orders = zeros(1, numel(nn));
for k = 1:numel(nn)
    n = nn(k);
    r(1,k) = quality(speech, getfield(encode_signal(speech, 'PCM',  'uniform',  n, 0), 'xr'));
    e = encode_signal(speech, 'DPCM', 'uniform',  n, 4); r(2,k) = quality(speech, e.xr); orders(k) = numel(e.a);
    r(3,k) = quality(speech, getfield(encode_signal(speech, 'PCM',  'lloydmax', n, 0), 'xr'));
    r(4,k) = quality(speech, getfield(encode_signal(speech, 'DPCM', 'lloydmax', n, 4), 'xr'));
end
gain = r(2,:) - r(1,:);
ok = all(gain > 0); fails = fails + ~ok;
check(ok, sprintf('DPCM beats PCM (uniform) at every n = 2..8: gain %s dB', mat2str(round(10*gain)/10)));
fprintf('      speech-like, n = 2..8  PCM uniform %s\n                              DPCM uniform %s\n', ...
        mat2str(round(10*r(1,:))/10), mat2str(round(10*r(2,:))/10));
fprintf('                              PCM Lloyd-Max %s\n                              DPCM Lloyd-Max %s\n', ...
        mat2str(round(10*r(3,:))/10), mat2str(round(10*r(4,:))/10));
fprintf('      predictor order chosen (max 4): %s\n', mat2str(orders));
bits_saved = interp1(r(2,:), nn, r(1,end)) ;
fprintf('      DPCM reaches 8-bit PCM quality (%.1f dB) at about %.1f bits per sample\n', r(1,end), bits_saved);

figure('Position', [100 100 720 430]);
plot(nn, r(1,:), 'o-', nn, r(2,:), 's-', nn, r(3,:), 'o--', nn, r(4,:), 's--', 'LineWidth', 1.3);
grid on; box on; xlabel('Bits per sample n'); ylabel('SQNR (dB)');
title('Speech-like signal: DPCM vs PCM');
legend('PCM uniform', 'DPCM uniform', 'PCM Lloyd-Max', 'DPCM Lloyd-Max', 'Location', 'northwest');
saveas(gcf, fullfile(media, 'sqnr_speech_dpcm.png'));

%% 5. Images at 3 bits per pixel
% Natural-like texture: neighbouring pixels are close, DPCM should win clearly.
% Hard edges: residuals are mostly 0 with large jumps, so a uniform residual
% quantizer wastes its levels; Lloyd-Max puts them where the residuals are.
imgs = {texture, img}; inames = {'texture', 'edges'};
P = zeros(2, 4); recon = cell(2, 4);
cfg = {'PCM','uniform'; 'DPCM','uniform'; 'PCM','lloydmax'; 'DPCM','lloydmax'};
for i = 1:2
    x = reshape(imgs{i}.', 1, []);
    for c = 1:4
        e = encode_signal(x, cfg{c,1}, cfg{c,2}, 3, 3);
        xr = min(max(e.xr, 0), 255);
        [~, P(i,c)] = quality(x, xr, 255);
        recon{i,c} = reshape(xr, 256, 256).';
    end
    fprintf('      %-7s 3 bits/pixel PSNR  PCM uniform %.1f | DPCM uniform %.1f | PCM Lloyd-Max %.1f | DPCM Lloyd-Max %.1f dB\n', ...
            inames{i}, P(i,:));
end
ok = P(1,2) > P(1,1) && P(1,4) > P(1,3) && P(2,4) > P(2,1) && P(2,4) > P(2,3);
fails = fails + ~ok;
check(ok, 'images: DPCM beats PCM on texture; DPCM with Lloyd-Max is best on hard edges');
x = reshape(texture.', 1, []);
info = struct('source', 3, 'method', 2, 'mode', 2, 'n', 3, 'fs', 0, 'rows', 256, 'cols', 256);
pk = build_packet(info, encode_signal(x, 'DPCM', 'lloydmax', 3, 3));
fprintf('      image packet %d bytes vs %d bytes at 8 bits per pixel (%.1fx smaller)\n', numel(pk), numel(x), numel(x)/numel(pk));

figure('Position', [100 100 1050 720]);
for i = 1:2
    tiles = {imgs{i}, recon{i,1}, recon{i,4}};
    names = {'Original, 8 bits/pixel', sprintf('PCM uniform, 3 bits: %.1f dB', P(i,1)), ...
             sprintf('DPCM Lloyd-Max, 3 bits: %.1f dB', P(i,4))};
    for k = 1:3
        subplot(2, 3, 3*(i-1) + k); imagesc(tiles{k}, [0 255]); colormap(gray); axis image off; title(names{k});
    end
end
saveas(gcf, fullfile(media, 'image_pcm_vs_dpcm.png'));

fprintf('\n%d failed\n', fails);

function out = ifelse(c, a, b)
    if c, out = a; else, out = b; end
end
