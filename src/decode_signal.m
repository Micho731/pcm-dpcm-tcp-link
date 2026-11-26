function xr = decode_signal(idx, codebook, a, x0)
%DECODE_SIGNAL  Inverse of encode_signal. PCM if a is empty, DPCM otherwise:
%   xr[k] = sum_j a(j) xr[k-j] + codebook(idx + 1), started from the p samples x0.
    idx = double(idx(:)).';
    if nargin < 3 || isempty(a)
        xr = codebook(idx + 1);
        return;
    end
    a = a(:).'; p = numel(a);
    e = codebook(idx + 1);
    N = numel(idx) + p;
    xr = zeros(1, N); xr(1:p) = x0(:).';
    buf = fliplr(xr(1:p));
    for k = p+1:N
        xr(k) = buf * a.' + e(k - p);
        buf = [xr(k), buf(1:end-1)];
    end
end
