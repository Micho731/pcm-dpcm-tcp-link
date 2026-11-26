function idx = unpack_bits(bytes, n, count)
%UNPACK_BITS  Inverse of pack_bits: returns count indices of n bits each.
    bytes = double(bytes(:)).';
    bits = zeros(8, numel(bytes));
    for b = 1:8
        bits(b, :) = bitget(bytes, 9 - b);
    end
    bits = reshape(bits, 1, []);
    bits = bits(1:count*n);
    idx = (2.^(n-1:-1:0)) * reshape(bits, n, count);
end
