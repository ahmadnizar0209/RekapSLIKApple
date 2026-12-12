"""Compare Swift outputs with the Python preview cell by cell (values and formulas per sheet).
Prints only cell references and counts unless --show is given (values can hold debtor data)."""
import os, sys, glob
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from xlsxdump import load
def same(a, b):
    if isinstance(a, (int, float)) and isinstance(b, (int, float)) and not isinstance(a, bool):
        return abs(a - b) < 1e-9
    return a == b
def compare(py, sw, show=False):
    A, B = load(py), load(sw)
    diffs = []
    if list(A) != list(B): diffs.append(('<sheets>', list(A), list(B)))
    for sh in A:
        a, b = A[sh], B.get(sh, {})
        for k in sorted(set(a) | set(b)):
            if not same(a.get(k), b.get(k)): diffs.append((sh + '!' + k, a.get(k), b.get(k)))
    return list(A), diffs
if __name__ == '__main__':
    pv, sw = sys.argv[1], sys.argv[2]; show = '--show' in sys.argv
    total = 0
    for f in sorted(glob.glob(os.path.join(pv, '*.xlsx'))):
        g = os.path.join(sw, os.path.basename(f))
        if not os.path.exists(g): print(os.path.basename(f), 'MISSING in swift output'); total += 1; continue
        sheets, d = compare(f, g)
        total += len(d)
        print(f'{os.path.basename(f)}\tsheets={len(sheets)}\tdiff_cells={len(d)}')
        for x in d: print('   ', x if show else x[0])
    print('TOTAL differing cells:', total)
