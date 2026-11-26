function [sine, speech, img, fs, texture] = test_signals()
%TEST_SIGNALS  Reproducible test inputs (all generated, no external files).
%   sine   : 1 V, 50 Hz sine, 2 s at 8 kHz
%   speech : speech-like signal, 2 s at 8 kHz: a 120 Hz pulse train through two
%            resonances (700 Hz and 1.5 kHz, like vowel formants) with a slow
%            loudness envelope
%   img    : 256 x 256 grayscale image with hard edges (gradients, discs, stripes), 0..255
%   texture: 256 x 256 grayscale natural-like texture (1/f noise, like photos), 0..255
    randn('seed', 1); rand('seed', 1); %#ok<RAND>
    fs = 8000; t = 0:1/fs:2;
    sine = sin(2*pi*50*t + 0.7);
    ex = zeros(size(t)); ex(1:round(fs/120):end) = 1; ex = ex + 0.05*randn(size(t));
    r1 = 0.97; f1 = 700; r2 = 0.95; f2 = 1500;
    den = conv([1 -2*r1*cos(2*pi*f1/fs) r1^2], [1 -2*r2*cos(2*pi*f2/fs) r2^2]);
    y = filter(1, den, ex);
    speech = y / max(abs(y)) .* (0.3 + 0.7*abs(sin(2*pi*1.5*t)));

    [X, Y] = meshgrid(linspace(-1, 1, 256));
    img = 110 + 70*X + 40*cos(3*pi*Y) .* exp(-2*(X.^2 + Y.^2));
    img(hypot(X + 0.35, Y + 0.3) < 0.28) = 230;
    img(hypot(X - 0.4, Y - 0.35) < 0.22) = 30;
    stripes = (X > 0.15 & X < 0.85 & Y > -0.85 & Y < -0.35);
    img(stripes) = 128 + 90*sign(sin(2*pi*6*X(stripes)));
    img = round(min(max(img, 0), 255));

    randn('seed', 3); %#ok<RAND>
    N = 256; [u, v] = meshgrid([0:N/2-1, -N/2:-1]);
    f = sqrt(u.^2 + v.^2); f(1) = 1;
    z = real(ifft2((randn(N) + 1i*randn(N)) ./ f.^1.6));
    texture = round((z - min(z(:))) / (max(z(:)) - min(z(:))) * 220 + 15);
end
