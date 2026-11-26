function a = lpc_coeffs(x, p, noise_var)
%LPC_COEFFS  Least-squares linear predictor x[n] ~ a(1)x[n-1] + ... + a(p)x[n-p].
%   noise_var (optional) adds the expected quantization-noise power to the
%   diagonal of the normal equations. In closed-loop DPCM the predictor sees
%   reconstructed (noisy) samples, and this keeps its gain from amplifying
%   that noise when only a few bits are used.
    if nargin < 3, noise_var = 0; end
    x = double(x(:));
    N = numel(x);
    if p < 1 || N <= 2*p, a = zeros(1, max(p,0)); return; end
    X = zeros(N-p, p);
    for k = 1:p
        X(:, k) = x(p+1-k:N-k);
    end
    a = ((X.'*X + (N-p)*noise_var*eye(p)) \ (X.'*x(p+1:N))).';
end
