import json, sys
gs = json.load(open(sys.argv[1]))
names = {12:'v1 short text',22:'v2 URL',64:'v5 ASCII',69:'v5 UTF-8 Polish',129:'v8 otpauth URI (L19)',150:'v8 otpauth long username',170:'v9 binary 0x00-0xA9',113:'v7 otpauth URI, 16-char secret',200:'v10 otpauth URI with tail',44:'v4 short otpauth URI',39:'v3 text',95:'v6 text',213:'v10 full capacity binary'}
out = []
for g in gs:
    rows = '\n'.join(f'        {"[" if i==0 else ","} "{r}"' for i, r in enumerate(g['rows']))
    out.append(f'''  , Golden
      {{ gName = {json.dumps(names[g['len']])}
      , gHex = "{g['hex']}"
      , gVersion = {g['version']}
      , gMask = {g['mask']}
      , gRows =
{rows}
        ]
      }}''')
body = '\n'.join(out)
body = '  [' + body[3:]
print(body + '\n  ]')
