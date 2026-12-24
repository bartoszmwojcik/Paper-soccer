import sys, zxingcpp
from PIL import Image
ok = bad = 0
for line in open(sys.argv[1]):
    h, v, m, *rows = line.split()
    want = b'' if h == '-' else bytes.fromhex(h)
    n = len(rows); q = 4; s = 6
    img = Image.new('L', ((n + 2*q)*s,)*2, 255)
    px = img.load()
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == '1':
                for y in range((r+q)*s, (r+q+1)*s):
                    for x in range((c+q)*s, (c+q+1)*s):
                        px[x, y] = 0
    res = zxingcpp.read_barcodes(img, formats=zxingcpp.BarcodeFormat.QRCode)
    got = res[0].bytes if res else None
    info = (res[0].symbology_identifier, res[0].ec_level, getattr(res[0], 'version', '?')) if res else None
    good = got == want
    ok += good; bad += not good
    print(f'len={len(want):3d} v={v:>2} mask={m} decoded={"yes" if res else "NO"} equal={good} {info}')
print(f'{ok} equal, {bad} not')
