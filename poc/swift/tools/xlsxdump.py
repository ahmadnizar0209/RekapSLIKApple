"""Stdlib-only xlsx reader: dumps {sheet: {cell: (value, formula)}}. Used to compare Swift vs Python outputs."""
import zipfile, re, sys, xml.etree.ElementTree as ET
NS = {'m': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main',
      'r': 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'}
RID = '{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id'
def load(path):
    z = zipfile.ZipFile(path)
    ss = []
    if 'xl/sharedStrings.xml' in z.namelist():
        for si in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si', NS):
            ss.append(''.join(t.text or '' for t in si.iter('{%s}t' % NS['m'])))
    rels = {r.get('Id'): r.get('Target') for r in ET.fromstring(z.read('xl/_rels/workbook.xml.rels'))}
    wb = ET.fromstring(z.read('xl/workbook.xml'))
    out = {}
    for s in wb.find('m:sheets', NS):
        tgt = rels[s.get(RID)].lstrip('/')
        if not tgt.startswith('xl/'): tgt = 'xl/' + tgt
        root = ET.fromstring(z.read(tgt))
        cells = {}
        for c in root.iter('{%s}c' % NS['m']):
            t = c.get('t'); v = c.find('m:v', NS); f = c.find('m:f', NS); is_ = c.find('m:is', NS)
            val = None
            if t == 's' and v is not None: val = ss[int(v.text)]
            elif t == 'inlineStr' and is_ is not None: val = ''.join(x.text or '' for x in is_.iter('{%s}t' % NS['m']))
            elif t == 'str': val = v.text if v is not None else None
            elif t == 'b': val = bool(int(v.text))
            elif v is not None and v.text is not None:
                x = float(v.text); val = int(x) if x == int(x) else x
            fx = ('=' + f.text) if f is not None and f.text else None
            if val is None and fx is None: continue
            if val == '' and fx is None: continue
            cells[c.get('r')] = fx if fx else val
        out[s.get('name')] = cells
    return out
if __name__ == '__main__':
    for sh, cells in load(sys.argv[1]).items():
        print('==', sh)
        for k, v in cells.items(): print(k, repr(v))
