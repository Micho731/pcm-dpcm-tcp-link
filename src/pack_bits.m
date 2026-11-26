function bytes = pack_bits(idx, n)
%PACK_BITS  Pack n-bit indices into a uint8 stream, MSB first, zero-padded.
    idx = double(idx(:));
    B = zeros(numel(idx), n);
    for b = 1:n
        B(:, b) = bitget(idx, n - b + 1);
    end
    bits = reshape(B.', 1, []);
    pad = mod(-numel(bits), 8);
    bits = [bits, zeros(1, pad)];
    bytes = uint8((2.^(7:-1:0)) * reshape(bits, 8, []));
end
