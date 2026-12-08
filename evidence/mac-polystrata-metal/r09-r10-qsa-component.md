# Metal Packed Q4 QSA component

Qwen4's existing Metal sparse-index attention now reads preselected K/V rows
directly from canonical Packed Q4_0. The non-MMA selector handles both batch and
split/merge; neither allocates a Q8 or FP16 K/V copy. Policy and index selection
are unchanged. This does not implement CUDA BasinKV or validate a full model.

Both new real Metal cases passed independent CPU softmax/parity on the same
selected rows, with null unpacked inputs: eight queries at width 256 (max abs
4.1586567e-08) and two split/ring queries at width 256 (4.9417206e-08).
Packed storage was byte-identical in both cases. The four previous cases
also passed. Process wall 0.58 s, peak physical 181,256,864 B, swap and
8080 health unchanged.
