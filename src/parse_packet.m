function [info, idx, codebook, a, x0, status] = parse_packet(bytes)
%PARSE_PACKET  Inverse of build_packet.
%   status: 'ok', 'incomplete' (more bytes still to come), or an error text.
    info = struct(); idx = []; codebook = []; a = []; x0 = [];
    bytes = uint8(bytes(:).');
    if numel(bytes) < 8, status = 'incomplete'; return; end
    if ~isequal(char(bytes(1:4)), 'DCM1'), status = 'bad header (not a DCM1 packet)'; return; end
    total = double(typecast(bytes(5:8), 'uint32'));
    if numel(bytes) < total, status = 'incomplete'; return; end
    bytes = bytes(1:total);
    if adler32(bytes(1:end-4)) ~= double(typecast(bytes(end-3:end), 'uint32'))
        status = 'checksum mismatch'; return;
    end
    pos = 9;
    hdr = typecast(bytes(pos:pos+12*8-1), 'double'); pos = pos + 12*8;
    names = {'version','source','method','mode','n','fs','count','rows','cols','p','L','payloadBytes'};
    for k = 1:12, info.(names{k}) = hdr(k); end
    a = typecast(bytes(pos:pos+info.p*8-1), 'double'); pos = pos + info.p*8;
    x0 = typecast(bytes(pos:pos+info.p*8-1), 'double'); pos = pos + info.p*8;
    if info.p == 0, a = []; x0 = []; end
    codebook = typecast(bytes(pos:pos+info.L*8-1), 'double'); pos = pos + info.L*8;
    payload = bytes(pos:pos+info.payloadBytes-1);
    idx = unpack_bits(payload, info.n, info.count);
    status = 'ok';
end
