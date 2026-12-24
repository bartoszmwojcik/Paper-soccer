import json, sys, qrcode
from qrcode.util import QRData, MODE_8BIT_BYTE
gs = json.load(open(sys.argv[1]))
for g in gs:
    b = bytes.fromhex(g['hex'])
    q = qrcode.QRCode(version=g['version'], error_correction=qrcode.constants.ERROR_CORRECT_M, border=0, mask_pattern=g['mask'])
    q.add_data(QRData(b, mode=MODE_8BIT_BYTE), optimize=0)
    q.make(fit=False)
    rows = [''.join('1' if x else '0' for x in r) for r in q.get_matrix()]
    qa = qrcode.QRCode(version=g['version'], error_correction=qrcode.constants.ERROR_CORRECT_M, border=0)
    qa.add_data(QRData(b, mode=MODE_8BIT_BYTE), optimize=0); qa.make(fit=False)
    print(g['len'], 'v', g['version'], 'forced-mask', g['mask'], 'equal', rows == g['rows'], 'qrcode-own-mask', qa.mask_pattern)
