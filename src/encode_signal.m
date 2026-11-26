function enc = encode_signal(x, method, mode, n, p)
%ENCODE_SIGNAL  PCM or DPCM encoding of a 1-D signal.
%   enc = encode_signal(x, 'PCM'|'DPCM', 'uniform'|'lloydmax'|'mulaw', n, p)
%   enc.idx       level indices 0 .. 2^n-1 (what is transmitted)
%   enc.codebook  reconstruction levels (sent in the packet header)
%   enc.a         predictor coefficients (DPCM only, empty for PCM)
%   enc.x0        first p samples, sent as-is to start the predictor (DPCM only)
%   enc.xr        the signal the receiver will reconstruct
%
%   DPCM is closed-loop: each prediction uses already-reconstructed samples,
%   exactly as the decoder will, so quantization errors do not build up.
%   The residual quantizer is designed on the closed-loop residuals and made
%   symmetric. p is the maximum predictor order; the order actually used is
%   numel(enc.a).
    x = double(x(:)).';
    switch upper(method)
        case 'PCM'
            q = design_quantizer(x, n, mode);
            enc.idx = quantize_idx(x, q.thresholds);
            enc.codebook = q.codebook;
            enc.a = []; enc.x0 = [];
            enc.xr = q.codebook(enc.idx + 1);
        case 'DPCM'
            % The encoder knows the signal, so it tries predictor orders 1..p,
            % each with plain and noise-aware coefficients, and keeps the one
            % with the best closed-loop result (what the receiver will get).
            p = max(1, round(p));
            best = -inf;
            for k = 1:p
                noise_var = 0;
                for pass = 1:2
                    a = lpc_coeffs(x, k, noise_var);
                    x0 = x(1:k);
                    pred_open = filter([0 a], 1, x);
                    e_design = x(k+1:end) - pred_open(k+1:end);      % open-loop residual
                    for qpass = 1:2
                        q = design_quantizer([e_design, -e_design], n, mode);
                        [idx, xr, e_closed] = dpcm_loop(x, a, x0, q);
                        e_design = e_closed;
                    end
                    score = quality(x, xr);
                    if score > best
                        best = score;
                        enc.idx = idx; enc.codebook = q.codebook; enc.a = a; enc.x0 = x0; enc.xr = xr;
                    end
                    noise_var = mean((x - xr).^2);
                end
            end
        otherwise
            error('Unknown method: %s', method);
    end
end

function [idx, xr, e_closed] = dpcm_loop(x, a, x0, q)
    p = numel(a); N = numel(x);
    xr = zeros(1, N); xr(1:p) = x0;
    idx = zeros(1, N - p); e_closed = zeros(1, N - p);
    t = q.thresholds; c = q.codebook;
    buf = fliplr(x0);                          % newest first
    for k = p+1:N
        pred = buf * a.';
        e = x(k) - pred;
        i = sum(e > t);
        idx(k - p) = i; e_closed(k - p) = e;
        xr(k) = pred + c(i + 1);
        buf = [xr(k), buf(1:end-1)];
    end
end
