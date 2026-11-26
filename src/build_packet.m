function bytes = build_packet(info, enc)
%BUILD_PACKET  Serialize one encoded message for TCP.
%   Layout (little-endian):
%     'DCM1'                        4 bytes  magic
%     total length                  uint32   whole packet, so the receiver knows when it is complete
%     header                        12 doubles
%       [version source method mode n fs count rows cols p L payloadBytes]
%       (count = number of indices; the signal has count + p samples)
%     predictor coefficients        p doubles
%     start samples                 p doubles (DPCM: first p samples, sent as-is)
%     codebook                      L doubles
%     payload                       packed n-bit indices
%     checksum                      uint32   Adler-32 of everything before it
%   info.source: 1 sine, 2 audio, 3 image; info.method: 1 PCM, 2 DPCM;
%   info.mode: 1 uniform, 2 Lloyd-Max, 3 mu-law.
    payload = pack_bits(enc.idx, info.n);
    a = enc.a(:).'; p = numel(a);
    L = numel(enc.codebook);
    hdr = [1, info.source, info.method, info.mode, info.n, info.fs, numel(enc.idx), ...
           info.rows, info.cols, p, L, numel(payload)];
    body = [typecast(double(hdr), 'uint8'), typecast(double(a), 'uint8'), ...
            typecast(double(enc.x0(:).'), 'uint8'), ...
            typecast(double(enc.codebook(:).'), 'uint8'), payload(:).'];
    total = 4 + 4 + numel(body) + 4;
    head = [uint8('DCM1'), typecast(uint32(total), 'uint8')];
    msg = [head, body];
    bytes = [msg, typecast(uint32(adler32(msg)), 'uint8')];
    bytes = uint8(bytes);
end
