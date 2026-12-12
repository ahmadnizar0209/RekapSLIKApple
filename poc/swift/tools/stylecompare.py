"""Compare styling (per-cell resolved font/fill/border/alignment/number format, merges, widths,
row heights, gridlines, page setup, print area) between the Python preview and the Swift output."""
import zipfile, sys, os, glob, xml.etree.ElementTree as ET
M = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'
def styles(z):
    st = ET.fromstring(z.read('xl/styles.xml'))
    fmts = {int(n.get('numFmtId')): n.get('formatCode') for n in st.iter(M + 'numFmt')}
    builtin = {0: 'General', 1: '0', 2: '0.00', 3: '#,##0', 4: '#,##0.00', 9: '0%', 10: '0.00%', 49: '@', 14: 'mm-dd-yy'}
    def col(e):
        c = e.find(M + 'color') if e is not None else None
        return (c.get('rgb') or c.get('theme')) if c is not None else None
    fonts = []
    for f in st.find(M + 'fonts'):
        g = lambda t: f.find(M + t)
        fonts.append((g('name').get('val') if g('name') is not None else None, float(g('sz').get('val')) if g('sz') is not None else None,
                      g('b') is not None and g('b').get('val', '1') not in ('0', 'false'), g('i') is not None and g('i').get('val', '1') not in ('0', 'false'), col(f)))
    fills = []
    for f in st.find(M + 'fills'):
        p = f.find(M + 'patternFill'); fg = p.find(M + 'fgColor') if p is not None else None
        fills.append((p.get('patternType') if p is not None else None, fg.get('rgb') if fg is not None else None))
    borders = []
    for b in st.find(M + 'borders'):
        borders.append(tuple((s, b.find(M + s).get('style') if b.find(M + s) is not None else None, col(b.find(M + s))) for s in ('left', 'right', 'top', 'bottom')))
    xfs = []
    for x in st.find(M + 'cellXfs'):
        a = x.find(M + 'alignment')
        al = tuple(sorted(a.attrib.items())) if a is not None else ()
        al = tuple(kv for kv in al if not (kv[0] == 'indent' and kv[1] == '0') and not (kv[0] == 'wrapText' and kv[1] in ('0', 'false')))
        fid = int(x.get('numFmtId', 0))
        fill = fills[int(x.get('fillId', 0))]
        xfs.append((fonts[int(x.get('fontId', 0))], fill if fill[0] == 'solid' else None, borders[int(x.get('borderId', 0))], al, fmts.get(fid, builtin.get(fid, fid))))
    return xfs
def sheets(path):
    z = zipfile.ZipFile(path); xfs = styles(z)
    wb = ET.fromstring(z.read('xl/workbook.xml'))
    names = [s.get('name') for s in wb.iter(M + 'sheet')]
    pa = {d.get('localSheetId'): d.text for d in wb.iter(M + 'definedName') if d.get('name') == '_xlnm.Print_Area'}
    out = {}
    for i, n in enumerate(names):
        root = ET.fromstring(z.read(f'xl/worksheets/sheet{i+1}.xml'))
        cells = {c.get('r'): xfs[int(c.get('s', 0))] for c in root.iter(M + 'c')}
        cells = {k: v for k, v in cells.items() if v != xfs[0]}
        merges = sorted(m.get('ref') for m in root.iter(M + 'mergeCell'))
        widths = {(c.get('min'), c.get('max')): float(c.get('width')) for c in root.iter(M + 'col')}
        heights = {r.get('r'): float(r.get('ht')) for r in root.iter(M + 'row') if r.get('ht')}
        sv = root.find(f'{M}sheetViews/{M}sheetView'); ps = root.find(M + 'pageSetup'); pr = root.find(f'{M}sheetPr/{M}pageSetUpPr')
        meta = dict(grid=sv.get('showGridLines'), orient=ps.get('orientation') if ps is not None else None,
                    fitW=ps.get('fitToWidth') if ps is not None else None, fitH=ps.get('fitToHeight') if ps is not None else None,
                    fitToPage=pr.get('fitToPage') if pr is not None else None, printArea=(pa.get(str(i)) or '').replace("'", ''))
        out[n] = dict(cells=cells, merges=merges, widths=widths, heights=heights, meta=meta)
    return out
if __name__ == '__main__':
    pv, sw = sys.argv[1], sys.argv[2]
    for f in sorted(glob.glob(os.path.join(pv, '*.xlsx'))):
        A, B = sheets(f), sheets(os.path.join(sw, os.path.basename(f)))
        for n in A:
            a, b = A[n], B[n]; probs = []
            cd = [k for k in set(a['cells']) | set(b['cells']) if a['cells'].get(k) != b['cells'].get(k)]
            if cd: probs.append(f'cell styles differ in {len(cd)} cells, e.g. ' + ', '.join(sorted(cd)[:3]))
            for key in ('merges', 'widths', 'heights', 'meta'):
                if a[key] != b[key]: probs.append(f'{key} differ')
            print(os.path.basename(f), n, 'styling identical' if not probs else probs)
            if cd and '--show' in sys.argv:
                k = sorted(cd)[0]; print('   PY', a['cells'].get(k)); print('   SW', b['cells'].get(k))
            for key in ('merges', 'widths', 'heights', 'meta'):
                if a[key] != b[key] and '--show' in sys.argv: print('  ', key, a[key], '|', b[key])
