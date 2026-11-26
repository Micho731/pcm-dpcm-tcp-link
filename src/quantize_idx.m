function idx = quantize_idx(x, thresholds)
%QUANTIZE_IDX  Level index 0 .. L-1 of each sample (number of thresholds below it).
    x = double(x(:)).';
    idx = zeros(size(x));
    for k = 1:numel(thresholds)
        idx = idx + (x > thresholds(k));
    end
end
