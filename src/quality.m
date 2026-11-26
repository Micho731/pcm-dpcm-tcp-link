function [sqnr_db, psnr_db] = quality(x, xr, peak)
%QUALITY  SQNR (signal power / error power) and PSNR (peak^2 / MSE), in dB.
    x = double(x(:)); xr = double(xr(:));
    err = x - xr;
    sqnr_db = 10*log10(sum(x.^2) / max(sum(err.^2), eps));
    if nargin < 3, peak = max(abs(x)); end
    psnr_db = 10*log10(peak^2 / max(mean(err.^2), eps));
end
