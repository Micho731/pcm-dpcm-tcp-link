function s = adler32(bytes)
%ADLER32  Adler-32 checksum of a uint8 vector (returned as double).
    d = double(bytes(:));
    MOD = 65521;
    A = 1; B = 0;
    chunk = 3800;                          % keeps sums exact in double precision
    for k = 1:chunk:numel(d)
        blk = d(k:min(k+chunk-1, end));
        m = numel(blk);
        B = mod(B + m*A + sum((m:-1:1).' .* blk), MOD);
        A = mod(A + sum(blk), MOD);
    end
    s = B * 65536 + A;
end
