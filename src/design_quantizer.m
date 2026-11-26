function q = design_quantizer(x, n, mode)
%DESIGN_QUANTIZER  Thresholds and reconstruction levels for an n-bit quantizer.
%   q = design_quantizer(x, n, mode) with mode 'uniform', 'lloydmax' or 'mulaw'.
%   q.thresholds : 1 x (L-1) decision boundaries, increasing
%   q.codebook   : 1 x L reconstruction levels, increasing (L = 2^n)
%   Every mode reduces to the same pair, so the decoder only needs the codebook.
    x = double(x(:)).';
    L = 2^n;
    lo = min(x); hi = max(x);
    if hi - lo < eps, hi = lo + 1; end
    switch lower(mode)
        case 'uniform'
            step = (hi - lo) / L;
            q.thresholds = lo + step*(1:L-1);
            q.codebook   = lo + step*((0:L-1) + 0.5);
        case 'mulaw'
            mu = 255;
            V  = max(abs([lo hi]));
            comp = @(v) sign(v) .* log(1 + mu*abs(v)/V) / log(1 + mu) * V;
            expd = @(y) sign(y) .* (V/mu) .* ((1 + mu).^(abs(y)/V) - 1);
            a = comp(lo); b = comp(hi);
            step = (b - a) / L;
            q.thresholds = expd(a + step*(1:L-1));
            q.codebook   = expd(a + step*((0:L-1) + 0.5));
        case 'lloydmax'
            % Lloyd-Max: alternate nearest-level thresholds and centroid levels.
            % Trained on at most 200k samples to keep it quick on long audio.
            if numel(x) > 2e5, x = x(round(linspace(1, numel(x), 2e5))); end
            q0 = design_quantizer(x, n, 'uniform');
            c = q0.codebook;
            for it = 1:100
                t = (c(1:end-1) + c(2:end)) / 2;
                idx = quantize_idx(x, t);
                c_old = c;
                for k = 1:L
                    sel = (idx == k-1);
                    if any(sel), c(k) = mean(x(sel)); end
                end
                c = sort(c);
                if max(abs(c - c_old)) < 1e-9 * (hi - lo), break; end
            end
            q.thresholds = (c(1:end-1) + c(2:end)) / 2;
            q.codebook   = c;
        otherwise
            error('Unknown quantizer mode: %s', mode);
    end
end
