import json, sys
import segno
from segno import encoder, consts
# segno 1.6.6 deviates from ISO/IEC 18004:2015 7.4.10: write_padding_bits adds
# 8 zero bits when the stream already ends on a codeword boundary (always the
# case for byte mode after a full terminator), so a 0x00 codeword appears
# before the pad codewords 0xEC 0x11. Patch it to the standard: pad only to the
# next boundary.
def write_padding_bits(buff, version, length):
    if version not in (consts.VERSION_M1, consts.VERSION_M3) and length % 8:
        buff.extend([0] * (8 - (length % 8)))
encoder.write_padding_bits = write_padding_bits
uri = 'otpauth://totp/Paper%20soccer:ala?secret=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30'
inputs = [
  b'Paper soccer',
  b'https://example.org/ps',
  b'0123456789 ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz',
  ('Za\u017c\u00f3\u0142\u0107 g\u0119\u015bl\u0105 ja\u017a\u0144 \u2014 paper soccer on the home network, 2026').encode('utf-8'),
  uri.encode(),
  ('otpauth://totp/Paper%20soccer:' + 'k'*24 + '?secret=' + 'A'*32 + '&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30').encode(),
  bytes(range(256))[:170],
  ('otpauth://totp/Paper%20soccer:ala?secret=JBSWY3DPEHPK3PXP&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30').encode(),
  (uri + '&' + 'x'*70).encode(),
  b'otpauth://totp/Paper%20soccer:bob?secret=ABC',
  b'Paper soccer: a pencil-and-paper game!!',
  b'The ball bounces off existing lines and edges of the pitch; reach the goal to score!! (R01-R07)',
  bytes(range(256))[:213],
]
out = []
for b in inputs:
    q = segno.make(b, mode='byte', error='m', boost_error=False, micro=False)
    v = q.version
    q2 = segno.make(b, mode='byte', error='m', boost_error=False, micro=False, version=v)
    assert q2.matrix == q.matrix
    rows = [''.join('1' if x else '0' for x in r) for r in q.matrix]
    out.append({'hex': b.hex(), 'len': len(b), 'version': v, 'mask': q.mask, 'error': q.error, 'mode': q.mode, 'rows': rows})
    print(len(b), v, q.mask, q.error, q.mode, file=sys.stderr)
json.dump(out, open(sys.argv[1], 'w'))
