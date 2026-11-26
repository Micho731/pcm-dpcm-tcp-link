# PCM / DPCM over TCP/IP (MATLAB)

Two MATLAB apps that digitize a sine wave, an audio clip or an image with PCM or DPCM, send it over a TCP/IP network as a compact, checksummed packet, and reconstruct it on the receiving computer.

**Built:** January 2026 · Digital Communication Systems course project

<p align="center">
  <img src="media/tx_image.png" width="49%" alt="Transmitter: image encoded with DPCM, Lloyd-Max, 3 bits per pixel, 40.3 dB PSNR, sent to 127.0.0.1">
  <img src="media/rx_image.png" width="49%" alt="Receiver: the same image decoded, checksum OK">
</p>

## Results

| Metric | Result |
| --- | --- |
| Uniform PCM on a full-scale sine | Within 1 dB of the 6.02n + 1.76 dB rule for n = 2–8 bits |
| DPCM vs PCM, speech-like signal | DPCM gains 3.6 to 8.6 dB at every n from 2 to 8 bits |
| Same quality with fewer bits | DPCM reaches the quality of 8-bit PCM (40.9 dB) at about 6.6 bits per sample |
| Image, 3 bits per pixel, natural-like texture | PCM 30.0 dB → DPCM with Lloyd-Max 50.0 dB PSNR |
| Image, 3 bits per pixel, hard edges | PCM 30.5 dB → DPCM with Lloyd-Max 33.3 dB PSNR |
| Packet size | 2 s of 8 kHz audio at 4 bits: 8.2 kB, 3.9× smaller than 16-bit raw |
| Packet integrity | Truncated packet → waits for more data; one flipped bit → rejected by the checksum; a packet split into 7 TCP chunks → reassembled correctly |

All numbers come from `tests/run_tests.m` (5 tests, all passing). The screenshots are the two apps running on one computer over 127.0.0.1.

<p align="center">
  <img src="media/tx_sine.png" width="70%" alt="Transmitter: 50 Hz sine, PCM uniform 4 bits, original vs encoded and quantization error">
</p>

<p align="center">
  <img src="media/sqnr_speech_dpcm.png" width="49%" alt="SQNR vs bits per sample, DPCM vs PCM, speech-like signal">
  <img src="media/sqnr_sine_pcm.png" width="49%" alt="SQNR vs bits per sample for a sine: uniform, Lloyd-Max and mu-law vs theory">
</p>

## How it works

```
Transmitter                                         Receiver
source ─► PCM or DPCM encoder ─► packet ── TCP ──► packet check ─► decoder ─► plot / play / save
          (n-bit level indices)   (header +          (checksum,     (codebook and predictor
                                   packed bits)       length)        come from the packet)
```

**Sources.**
- **Sine wave:** amplitude, frequency, sampling rate and duration are set in the app.
- **Audio:** a file (WAV, MP3, M4A or FLAC, up to 10 s, mixed to mono) or a microphone recording at 8 kHz.
- **Image:** any picture file, converted to grayscale and reduced to at most 512 pixels on its longer side. It is sent row by row, so DPCM predicts each pixel from its left neighbours.

**PCM.** Each sample is mapped to one of L = 2ⁿ levels. Three quantizers are available:
- **Uniform:** equal steps between the signal's minimum and maximum.
- **Lloyd-Max:** levels placed where the signal's values actually fall. The design alternates between "each threshold halfway between levels" and "each level at the mean of its samples" until the levels stop moving.
- **μ-law (μ = 255):** fine steps near zero and coarse steps at the peaks, as in telephone audio.

Every quantizer reduces to a list of thresholds (to encode) and a codebook of levels (to decode). The codebook travels in the packet, so the receiver decodes any of them the same way.

**DPCM.** Instead of each sample, DPCM sends the prediction error: the difference between the sample and a linear prediction from the previous samples. Neighbouring samples are similar, so the error is much smaller than the signal and needs fewer levels for the same quality.
- **Closed loop:** the encoder predicts from the *reconstructed* samples, exactly as the decoder will, so quantization errors cannot build up.
- **Predictor:** least-squares coefficients, up to order p. The encoder tries each order (with and without allowing for quantization noise) and keeps the one whose real reconstruction is best.
- **Error quantizer:** designed on the closed-loop errors and made symmetric.

**Packet** (little-endian):

| Field | Size |
| --- | --- |
| `DCM1` magic + total length | 8 bytes |
| version, source, method, quantizer, n, fs, count, rows, cols, p, L, payload size | 12 doubles |
| predictor coefficients and first p samples (DPCM) | 2p doubles |
| codebook | L doubles |
| level indices, packed n bits each | ⌈count·n/8⌉ bytes |
| Adler-32 checksum | 4 bytes |

The receiver reads the length first, so it knows when the whole packet has arrived even when TCP delivers it in pieces. Everything it needs (sampling rate, image size, method, levels, predictor) is in the header, so nothing has to be typed in on the receiving side.

<p align="center">
  <img src="media/image_pcm_vs_dpcm.png" width="90%" alt="Images at 3 bits per pixel: original, PCM uniform, DPCM Lloyd-Max, for a natural-like texture and for hard edges">
</p>

## Engineering notes

- **Why the predictor order is chosen by the encoder.** A high-order predictor fits the signal best, but in closed loop it also feeds back quantization noise, amplified by its coefficients. With only 2–3 bits that noise can grow until the reconstruction fails. Trying each order and keeping the best real result settles this automatically: on the speech-like signal it picks order 2 at 2–4 bits and order 4 at 5–8 bits.
- **Edges vs smooth content.** On smooth, natural-like content DPCM wins by 15–20 dB at 3 bits. On hard edges the prediction error is near zero almost everywhere, with rare large jumps. A uniform error quantizer then wastes most of its levels on the jumps and loses to plain PCM (25.0 vs 30.5 dB). Lloyd-Max puts the levels where the errors actually are and wins again (33.3 dB). That is why the quantizer choice matters as much as PCM vs DPCM.
- **μ-law on a sine.** μ-law spends its fine steps near zero, which suits speech (mostly quiet, with occasional peaks) but not a full-scale sine. On the sine it scores about 12 dB below uniform. It is included for audio.
- **Bits, not doubles.** The level indices are packed n bits at a time, MSB first, so a 3-bit stream really costs 3 bits per sample plus a small header.

## Repository layout

```
src/
  TransmitterApp.m    source, encoder settings, plots, send
  ReceiverApp.m       listen, check, decode, plot, play, save
  design_quantizer.m  uniform / Lloyd-Max / mu-law thresholds and codebook
  quantize_idx.m      sample -> level index
  lpc_coeffs.m        least-squares predictor (optionally noise-aware)
  encode_signal.m     PCM and closed-loop DPCM encoder
  decode_signal.m     PCM and DPCM decoder
  pack_bits.m         n-bit indices -> bytes
  unpack_bits.m       bytes -> n-bit indices
  build_packet.m      packet writer
  parse_packet.m      packet reader and checker
  adler32.m           checksum
  quality.m           SQNR and PSNR
tests/
  run_tests.m         round trips, integrity, quality vs theory; saves the figures
  test_signals.m      generated test signal, speech-like signal and test images
media/                figures from the tests
```

## Run it

MATLAB R2021a or newer, no toolboxes.

1. Open the `src` folder in MATLAB.
2. Type `ReceiverApp` and click **Start listening** (port 50000).
3. In a second MATLAB window (or on another computer), type `TransmitterApp`.
4. Choose a source and click **Load / Record source**, choose the method, quantizer and bits, then click **Encode**. The plots show what the receiver will get, with its SQNR or PSNR.
5. Enter the receiver's IP (127.0.0.1 on the same computer) and click **Send**.
6. In the receiver, click **Receive and decode**, then **Play** or **Save**.

On two computers, the receiver's firewall must allow incoming connections on the port.

**Tests:** open `tests` and run `run_tests`. It takes a minute or two and rewrites the figures in `media/`. The codec and tests also run in GNU Octave (move the `ifelse` function to the top of `run_tests.m` first).

## Challenges and fixes

- **Receiver needing the sender's settings.** Putting the sampling rate, image size, quantizer levels and predictor in the packet header means the receiver decodes anything with no input.
- **TCP delivers a stream, not messages.** A large packet can arrive in several reads. The length field and a receive buffer reassemble it, and the checksum rejects anything corrupted.
- **DPCM at very low bit rates.** Closed-loop prediction with noise-aware, automatically chosen predictor order keeps DPCM ahead of PCM even at 2 bits per sample.

## Limitations and next steps

- One packet per message: no streaming, no retransmission beyond what TCP already does.
- Images are grayscale and predicted along rows only. A 2-D predictor (left, top and top-left pixels) would do better on edges.
- Next: adaptive DPCM (step size following the signal, as in ADPCM telephony), and colour images.

## Author

**Michel Salame** — [LinkedIn](https://www.linkedin.com/in/michel-salame)
