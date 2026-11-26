function ReceiverApp()
    % PCM / DPCM Receiver
    % Listens on a TCP port, collects one packet from TransmitterApp, checks it,
    % decodes it with the codebook and predictor carried in the packet, and
    % shows, plays or saves the result. No settings need to match the sender.
    % Requires MATLAB R2021a or newer (tcpserver). No toolboxes.

    R = struct('server', [], 'buf', uint8([]), 'info', [], 'xr', []);

    fig = uifigure('Name', 'PCM / DPCM Receiver', 'Position', [100 100 1180 700], ...
                   'CloseRequestFcn', @(~,~) onClose());
    g = uigridlayout(fig, [2 2]);
    g.ColumnWidth = {280, '1x'};
    g.RowHeight = {'1x', 150};

    ctl = uipanel(g, 'Title', 'Receiver');
    ctl.Layout.Row = [1 2]; ctl.Layout.Column = 1;
    cg = uigridlayout(ctl, [10 2]);
    cg.RowHeight = repmat({28}, 1, 10);
    cg.ColumnWidth = {100, '1x'};

    uilabel(cg, 'Text', 'Port');
    portEF = uieditfield(cg, 'numeric', 'Value', 50000, 'Limits', [1 65535], ...
                         'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d');
    listenBtn = uibutton(cg, 'Text', 'Start listening', 'FontWeight', 'bold', ...
                         'BackgroundColor', [0.25 0.6 0.35], 'FontColor', [1 1 1], ...
                         'ButtonPushedFcn', @(~,~) onListen());
    listenBtn.Layout.Column = [1 2];
    rxBtn = uibutton(cg, 'Text', 'Receive and decode', 'FontWeight', 'bold', ...
                     'BackgroundColor', [0.25 0.55 0.85], 'FontColor', [1 1 1], ...
                     'ButtonPushedFcn', @(~,~) onReceive());
    rxBtn.Layout.Column = [1 2];
    playBtn = uibutton(cg, 'Text', 'Play', 'ButtonPushedFcn', @(~,~) onPlay());
    saveBtn = uibutton(cg, 'Text', 'Save', 'ButtonPushedFcn', @(~,~) onSave());
    infoLbl = uilabel(cg, 'Text', 'Not listening.', 'WordWrap', 'on', 'VerticalAlignment', 'top');
    infoLbl.Layout.Column = [1 2]; infoLbl.Layout.Row = [5 10];

    ax = uiaxes(g); ax.Layout.Row = 1; ax.Layout.Column = 2;
    title(ax, 'Received message');
    logTA = uitextarea(g, 'Editable', 'off', 'FontName', 'Consolas', 'Value', {'>> Ready.'});
    logTA.Layout.Row = 2; logTA.Layout.Column = 2;

    function onListen()
        try
            if ~isempty(R.server), delete(R.server); end
            R.server = tcpserver('0.0.0.0', portEF.Value);
            R.buf = uint8([]);
            infoLbl.Text = sprintf('Listening on port %d. Send from the transmitter, then press Receive.', portEF.Value);
            logMsg(sprintf('Listening on port %d.', portEF.Value));
        catch ME
            logMsg(['Could not start the server: ' ME.message]);
        end
    end

    function onReceive()
        if isempty(R.server), logMsg('Press Start listening first.'); return; end
        if R.server.NumBytesAvailable > 0
            R.buf = [R.buf, read(R.server, R.server.NumBytesAvailable, 'uint8')];
        end
        [info, idx, codebook, a, x0, status] = parse_packet(R.buf);
        switch status
            case 'incomplete'
                logMsg(sprintf('%d bytes so far, packet not complete yet. Press Receive again.', numel(R.buf)));
                return;
            case 'ok'
            otherwise
                logMsg(['Packet rejected: ' status '. Buffer cleared.']);
                R.buf = uint8([]);
                return;
        end
        total = double(typecast(R.buf(5:8), 'uint32'));
        R.buf = R.buf(total+1:end);               % keep anything that arrived after this packet
        R.info = info;
        R.xr = decode_signal(idx, codebook, a, x0);
        show();
    end

    function show()
        I = R.info;
        methodNames = {'PCM', 'DPCM'}; modes = {'uniform', 'Lloyd-Max', 'mu-law'};
        sources = {'sine wave', 'audio', 'image'};
        cla(ax); legend(ax, 'off');
        if I.source == 3
            img = reshape(min(max(R.xr, 0), 255), I.cols, I.rows).';
            imagesc(ax, img); colormap(ax, gray); axis(ax, 'image'); ax.XTick = []; ax.YTick = [];
            title(ax, sprintf('Received image (%d x %d)', I.cols, I.rows));
            extra = sprintf('%d x %d pixels', I.cols, I.rows);
        else
            t = (0:numel(R.xr)-1) / I.fs;
            plot(ax, t, R.xr); xlabel(ax, 'Time (s)'); ylabel(ax, 'Amplitude');
            title(ax, 'Received signal');
            if I.source == 1                       % sine: zoom to about 5 cycles of the main tone
                X = abs(fft(R.xr - mean(R.xr)));
                [~, k] = max(X(2:floor(numel(X)/2)));
                f0 = k * I.fs / numel(R.xr);
                if f0 > 0, xlim(ax, [0 min(t(end), 5/f0)]); end
            end
            extra = sprintf('%d samples at %g Hz (%.2f s)', numel(R.xr), I.fs, numel(R.xr)/I.fs);
        end
        txt = sprintf(['Checksum OK\nSource: %s\nMethod: %s, %s quantizer\n' ...
                       'Bits per sample: %d\n%s'], ...
                      sources{I.source}, methodNames{I.method}, modes{I.mode}, I.n, extra);
        if I.method == 2, txt = sprintf('%s\nPredictor order: %d', txt, I.p); end
        infoLbl.Text = txt;
        logMsg(sprintf('Decoded %s message (%s, n = %d).', sources{I.source}, methodNames{I.method}, I.n));
    end

    function onPlay()
        if isempty(R.xr) || R.info.source == 3, return; end
        sound(R.xr / max(abs(R.xr) + eps), R.info.fs);
    end

    function onSave()
        if isempty(R.xr), return; end
        if R.info.source == 3
            [f, p] = uiputfile('received.png');
            if isequal(f, 0), return; end
            imwrite(uint8(reshape(min(max(R.xr, 0), 255), R.info.cols, R.info.rows).'), fullfile(p, f));
        else
            [f, p] = uiputfile('received.wav');
            if isequal(f, 0), return; end
            audiowrite(fullfile(p, f), R.xr / max(abs(R.xr) + eps), R.info.fs);
        end
        logMsg(['Saved ' f '.']);
    end

    function onClose()
        if ~isempty(R.server), delete(R.server); end
        delete(fig);
    end

    function logMsg(m)
        logTA.Value = [logTA.Value; {['>> ' m]}];
        scroll(logTA, 'bottom');
    end
end
