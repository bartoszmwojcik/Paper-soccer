# QR golden fixtures (E53, spec L18)

The golden matrices are embedded in `test/QrCodeSpec.hs`. These scripts
regenerate and cross-check them; none of them runs in `cabal test`.

Run from this directory (`uv` from `~/.local/bin`):

```sh
# 1. Reference encoder: segno 1.6.6, byte mode, level M, no error boost.
uv run -q --with segno==1.6.6 python -I gen.py golden.json
python3 mkspec.py golden.json > goldens.hs.txt   # paste after `goldens =`

# 2. Second encoder: python-qrcode 8.2, unpatched, forced to the same
#    version and mask; prints equal True for every fixture.
uv run -q --with qrcode==8.2 python -I xqrcode.py golden.json

# 3. Independent decoder on our own output (from the repo root):
python3 -c "import json
for g in json.load(open('test/fixtures/qr/golden.json')): print(g['hex'], g['version'], g['mask'], *g['rows'])" > test/fixtures/qr/golden.txt
(cd test/fixtures/qr && cabal exec -- runghc -i../../../src Dump.hs) > test/fixtures/qr/mine.txt
uv run -q --with zxing-cpp --with pillow python -I test/fixtures/qr/decode.py test/fixtures/qr/mine.txt
```

segno 1.6.6 deviates from ISO/IEC 18004:2015 7.4.10 in one place:
`write_padding_bits` adds eight zero bits when the bit stream already ends on
a codeword boundary, which in byte mode after a full terminator is always the
case, so a `0x00` codeword precedes the pad codewords `0xEC 0x11`. `gen.py`
patches that function to pad only up to the next boundary. python-qrcode
(unpatched) then gives identical matrices at the same masks.

segno scores the masks with the format and version areas (and the dark
module) still light, adding them only after the mask is chosen (7.8); our
encoder does the same, and agrees with segno's mask on every fixture.

zxing-cpp returns no result for a symbol whose content is empty, so the empty
input is checked against python-qrcode instead.
