function TransmitterApp()
    % PCM / DPCM Transmitter
    % Pick a source (sine wave, audio file, microphone or image), encode it with
    % PCM or DPCM and a uniform, Lloyd-Max or mu-law quantizer, inspect the
    % result, then send it to ReceiverApp over TCP/IP.
    % Requires MATLAB R2021a or newer (tcpclient). No toolboxes.

    S = struct('x', [], 'fs', 8000, 'rows', 0, 'cols', 0, 'source', 1, ...
               'img', [], 'enc', [], 'packet', uint8([]));

    fig = uifigure('Name', 'PCM / DPCM Transmitter', 'Position', [60 60 1280 760]);
    g = uigridlayout(fig, [3 2]);
    g.ColumnWidth = {300, '1x'};
    g.RowHeight = {'1x', '1x', 140};

    % ---------- controls ----------
    ctl = uipanel(g, 'Title', 'Transmitter');
    ctl.Layout.Row = [1 3]; ctl.Layout.Column = 1;
    cg = uigridlayout(ctl, [19 2]);
    cg.RowHeight = repmat({26}, 1, 19);
    cg.ColumnWidth = {120, '1x'};

    lbl(cg, 'Source');
    srcDD = uidropdown(cg, 'Items', {'Sine wave', 'Audio file', 'Microphone', 'Image file'}, ...
                       'ValueChangedFcn', @(~,~) onSource());
    lbl(cg, 'Amplitude');            ampEF = uieditfield(cg, 'numeric', 'Value', 1);
    lbl(cg, 'Frequency fm (Hz)');    fmEF  = uieditfield(cg, 'numeric', 'Value', 50, 'Limits', [0 Inf]);
    lbl(cg, 'Sampling fs (Hz)');     fsEF  = uieditfield(cg, 'numeric', 'Value', 8000, 'Limits', [1 Inf]);
    lbl(cg, 'Duration (s)');         durEF = uieditfield(cg, 'numeric', 'Value', 1, 'Limits', [0.01 10]);
    loadBtn = uibutton(cg, 'Text', 'Load / Record source', 'ButtonPushedFcn', @(~,~) onLoad());
    loadBtn.Layout.Column = [1 2];

    lbl(cg, 'Method');               methDD = uidropdown(cg, 'Items', {'PCM', 'DPCM'});
    lbl(cg, 'Quantizer');            modeDD = uidropdown(cg, 'Items', {'Uniform', 'Lloyd-Max', 'mu-law'});
    lbl(cg, 'Bits per sample n');    nSP = uispinner(cg, 'Value', 4, 'Limits', [1 8], 'Step', 1);
    lbl(cg, 'Max predictor order');  pSP = uispinner(cg, 'Value', 4, 'Limits', [1 8], 'Step', 1);
    encBtn = uibutton(cg, 'Text', 'Encode', 'FontWeight', 'bold', ...
                      'BackgroundColor', [0.25 0.55 0.85], 'FontColor', [1 1 1], ...
                      'ButtonPushedFcn', @(~,~) onEncode());
    encBtn.Layout.Column = [1 2];
    playBtn = uibutton(cg, 'Text', 'Play original', 'ButtonPushedFcn', @(~,~) onPlay(false));
    playQBtn = uibutton(cg, 'Text', 'Play encoded', 'ButtonPushedFcn', @(~,~) onPlay(true));

    lbl(cg, 'Receiver IP');          ipEF = uieditfield(cg, 'text', 'Value', '127.0.0.1');
    lbl(cg, 'Port');                 portEF = uieditfield(cg, 'numeric', 'Value', 50000, ...
                                                          'Limits', [1 65535], 'RoundFractionalValues', 'on', ...
                                                          'ValueDisplayFormat', '%d');
    sendBtn = uibutton(cg, 'Text', 'Send', 'FontWeight', 'bold', ...
                       'BackgroundColor', [0.25 0.6 0.35], 'FontColor', [1 1 1], ...
                       'ButtonPushedFcn', @(~,~) onSend());
    sendBtn.Layout.Column = [1 2];
    statLbl = uilabel(cg, 'Text', '', 'WordWrap', 'on', 'FontWeight', 'bold');
    statLbl.Layout.Column = [1 2]; statLbl.Layout.Row = [18 19];

    % ---------- plots and log ----------
    ax1 = uiaxes(g); ax1.Layout.Row = 1; ax1.Layout.Column = 2;
    ax2 = uiaxes(g); ax2.Layout.Row = 2; ax2.Layout.Column = 2;
    logTA = uitextarea(g, 'Editable', 'off', 'FontName', 'Consolas', 'Value', {'>> Ready.'});
    logTA.Layout.Row = 3; logTA.Layout.Column = 2;

    onSource();

    % ================= callbacks =================
    function onSource()
        isSine = strcmp(srcDD.Value, 'Sine wave');
        set([ampEF fmEF fsEF], 'Enable', onoff(isSine));
        durEF.Enable = onoff(isSine || strcmp(srcDD.Value, 'Microphone'));
        isImg = strcmp(srcDD.Value, 'Image file');
        set([playBtn playQBtn], 'Enable', onoff(~isImg));
        S.x = []; S.enc = []; S.packet = uint8([]);
        cla(ax1); cla(ax2); statLbl.Text = '';
    end

    function onLoad()
        try
            switch srcDD.Value
                case 'Sine wave'
                    S.fs = fsEF.Value;
                    t = 0:1/S.fs:durEF.Value;
                    S.x = ampEF.Value * sin(2*pi*fmEF.Value*t);
                    S.source = 1; S.rows = 0; S.cols = 0;
                    if fmEF.Value >= S.fs/2
                        logMsg(sprintf('Warning: fm = %g Hz is not below fs/2 = %g Hz, the sine will alias.', ...
                               fmEF.Value, S.fs/2));
                    end
                case 'Audio file'
                    [f, pth] = uigetfile({'*.wav;*.mp3;*.m4a;*.flac', 'Audio files'});
                    if isequal(f, 0), return; end
                    [y, fs] = audioread(fullfile(pth, f));
                    y = mean(y, 2).';
                    y = y(1:min(end, round(10*fs)));          % keep at most 10 s
                    S.x = y; S.fs = fs; S.source = 2; S.rows = 0; S.cols = 0;
                case 'Microphone'
                    rec = audiorecorder(8000, 16, 1);
                    logMsg(sprintf('Recording %.1f s...', durEF.Value)); drawnow;
                    recordblocking(rec, durEF.Value);
                    S.x = getaudiodata(rec).'; S.fs = 8000; S.source = 2; S.rows = 0; S.cols = 0;
                case 'Image file'
                    [f, pth] = uigetfile({'*.png;*.jpg;*.jpeg;*.bmp;*.tif', 'Images'});
                    if isequal(f, 0), return; end
                    img = to_gray_512(imread(fullfile(pth, f)));
                    S.img = img; S.rows = size(img, 1); S.cols = size(img, 2);
                    S.x = reshape(img.', 1, []);              % row by row, so DPCM predicts along rows
                    S.fs = 0; S.source = 3;
            end
            S.enc = []; S.packet = uint8([]);
            showSource();
            logMsg(sprintf('Source ready: %d samples.', numel(S.x)));
        catch ME
            logMsg(['Load failed: ' ME.message]);
        end
    end

    function onEncode()
        if isempty(S.x), logMsg('Load a source first.'); return; end
        methodNames = {'PCM', 'DPCM'}; modes = {'uniform', 'lloydmax', 'mulaw'};
        mi = find(strcmp(methDD.Value, methodNames));
        qi = find(strcmp(modeDD.Value, {'Uniform', 'Lloyd-Max', 'mu-law'}));
        n = nSP.Value;
        logMsg(sprintf('Encoding with %s, %s quantizer, n = %d...', methDD.Value, modeDD.Value, n)); drawnow;
        S.enc = encode_signal(S.x, methodNames{mi}, modes{qi}, n, pSP.Value);
        info = struct('source', S.source, 'method', mi, 'mode', qi, 'n', n, ...
                      'fs', S.fs, 'rows', S.rows, 'cols', S.cols);
        S.packet = build_packet(info, S.enc);

        rawBits = 16; if S.source == 3, rawBits = 8; end
        rawBytes = numel(S.x) * rawBits / 8;
        if S.source == 3
            [~, q] = quality(S.x, min(max(S.enc.xr, 0), 255), 255);
            qtxt = sprintf('PSNR %.1f dB', q);
        else
            qtxt = sprintf('SQNR %.1f dB', quality(S.x, S.enc.xr));
        end
        statLbl.Text = sprintf('%s | packet %s (%.1fx smaller than %d-bit raw)', ...
                               qtxt, kb(numel(S.packet)), rawBytes/numel(S.packet), rawBits);
        if mi == 2, logMsg(sprintf('Predictor order used: %d, a = %s', numel(S.enc.a), mat2str(S.enc.a, 3))); end
        logMsg(['Encoded: ' statLbl.Text]);
        showEncoded();
    end

    function onPlay(encoded)
        if isempty(S.x) || S.source == 3, return; end
        if encoded
            if isempty(S.enc), logMsg('Encode first.'); return; end
            y = S.enc.xr;
        else
            y = S.x;
        end
        sound(y / max(abs(y) + eps), S.fs);
    end

    function onSend()
        if isempty(S.packet), logMsg('Encode first.'); return; end
        try
            c = tcpclient(ipEF.Value, portEF.Value, 'Timeout', 10);
            write(c, S.packet);
            clear c
            logMsg(sprintf('Sent %s to %s:%d.', kb(numel(S.packet)), ipEF.Value, portEF.Value));
        catch ME
            logMsg(['Send failed: ' ME.message ' (is the receiver listening?)']);
        end
    end

    % ================= plotting =================
    function showSource()
        cla(ax1); cla(ax2);
        if S.source == 3
            imagesc(ax1, S.img); colormap(ax1, gray); axis(ax1, 'image'); ax1.XTick = []; ax1.YTick = [];
            title(ax1, sprintf('Original image (%d x %d)', S.cols, S.rows));
        else
            t = (0:numel(S.x)-1) / S.fs;
            plot(ax1, t, S.x); xlabel(ax1, 'Time (s)'); ylabel(ax1, 'Amplitude');
            title(ax1, 'Original signal'); zoomTime(ax1);
            [f, X] = spectrum(S.x, S.fs);
            plot(ax2, f, X); xlabel(ax2, 'Frequency (Hz)'); ylabel(ax2, '|X(f)|');
            title(ax2, 'Original spectrum');
        end
    end

    function showEncoded()
        cla(ax2);
        if S.source == 3
            imagesc(ax2, reshape(min(max(S.enc.xr, 0), 255), S.cols, S.rows).');
            colormap(ax2, gray); axis(ax2, 'image'); ax2.XTick = []; ax2.YTick = [];
            title(ax2, 'What the receiver will see');
        else
            t = (0:numel(S.x)-1) / S.fs;
            cla(ax1);
            plot(ax1, t, S.x, t, S.enc.xr); legend(ax1, 'original', 'encoded');
            xlabel(ax1, 'Time (s)'); ylabel(ax1, 'Amplitude'); title(ax1, 'Original vs encoded'); zoomTime(ax1);
            plot(ax2, t, S.x - S.enc.xr); xlabel(ax2, 'Time (s)'); ylabel(ax2, 'Error');
            title(ax2, 'Quantization error'); zoomTime(ax2);
        end
    end

    function zoomTime(ax)
        if S.source == 1 && fmEF.Value > 0
            xlim(ax, [0 min(numel(S.x)/S.fs, 5/fmEF.Value)]);
        end
    end

    function logMsg(m)
        logTA.Value = [logTA.Value; {['>> ' m]}];
        scroll(logTA, 'bottom');
    end
end

% ================= helpers =================
function lbl(parent, txt)
    uilabel(parent, 'Text', txt);
end

function s = onoff(tf)
    if tf, s = 'on'; else, s = 'off'; end
end

function s = kb(bytes)
    if bytes < 1024, s = sprintf('%d B', bytes); else, s = sprintf('%.1f kB', bytes/1024); end
end

function [f, X] = spectrum(x, fs)
    N = numel(x);
    X = abs(fft(x)) / N;
    X = X(1:floor(N/2)+1); X(2:end) = 2*X(2:end);
    f = (0:floor(N/2)) * fs / N;
end

function img = to_gray_512(img)
    % Grayscale 0..255 double, at most 512 pixels on the longer side.
    img = double(img);
    if size(img, 3) == 3
        img = 0.2989*img(:,:,1) + 0.5870*img(:,:,2) + 0.1140*img(:,:,3);
    end
    if max(img(:)) <= 1, img = 255 * img; end
    k = ceil(max(size(img)) / 512);
    if k > 1                                        % block-average downscale, no toolbox needed
        r = floor(size(img,1)/k)*k; c = floor(size(img,2)/k)*k;
        img = img(1:r, 1:c);
        img = squeeze(mean(mean(reshape(img, k, r/k, k, c/k), 1), 3));
    end
    img = round(img);
end
