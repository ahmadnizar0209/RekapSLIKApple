import re,glob,os,sys,datetime
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import openpyxl
from openpyxl.styles import PatternFill
from builder import build
MON={'Januari':1,'Februari':2,'Maret':3,'April':4,'Mei':5,'Juni':6,'Juli':7,'Agustus':8,'September':9,'Oktober':10,'November':11,'Desember':12}
DATE=r'(\d{2}) ([A-Z][a-z]+) (\d{4})'
def todate(d):
    m=re.fullmatch(DATE,d or '')
    return datetime.datetime(int(m.group(3)),MON[m.group(2)],int(m.group(1))) if m else None
def field(block,label,date=False):
    m=re.search(r'(?<!\S)'+re.escape(label)+r'[ \t]{2,}(\S(?:.*?\S)?)(?=[ \t]{2,}|$)',block,re.M)
    v=m.group(1).strip() if m else ''
    if date and not re.fullmatch(DATE,v): v=''
    return v
def money(s):
    s=s.replace('Rp','').strip()
    return int(s.split(',')[0].replace('.','')) if s else None
def address(t,pos):
    """Alamat block after an identity line: street (may wrap) + Kelurahan, Kecamatan, Kab/Kota, Kode Pos."""
    h=re.compile(r'^(Alamat\s+Kelurahan.*)$',re.M).search(t,pos)
    if not h or h.start()-pos>400: return ''
    hdr=h.group(1); cut=[hdr.find(x) for x in ('Kelurahan','Kecamatan','Kabupaten','Kode Pos','Negara')]
    lines=[]
    for ln in t[h.end():].split('\n')[1:]:
        if ln.startswith('Pekerjaan') or len(lines)>6: break
        if ln.strip(): lines.append(ln)
    if not lines: return ''
    first=lines[0]
    seg=lambda a,b: first[a:b].strip() if a>0 else ''
    street=' '.join([first[:cut[0]].strip()]+[l.strip() for l in lines[1:]])
    parts=[street,seg(cut[0],cut[1]),seg(cut[1],cut[2]),seg(cut[2],cut[3]),seg(cut[3],cut[4])]
    return ', '.join(x for x in parts if x)
def parse(t):
    pages=t.split('\f')
    business='Nama Debitur' in t[:6000] and 'Bentuk BU' in t[:6000]
    nm=re.search(r'^Nama\s.*\n(.+?)(?:\s{2,}|$)',t,re.M)
    d=dict(nama=nm.group(1).strip() if nm else '',business=business,ids=[])
    if business:
        for m in re.finditer(r'^(Nama Debitur\s+NPWP.*)\n\s*\n(.+)\n(.+)',t,re.M):
            h,l1,l2=m.group(1),m.group(2),m.group(3)
            c0=h.find('No/Tgl Akta'); c1=h.find('Pelapor')
            npwp=re.search(r'\s(\d{15,16})\s',l1); akta=re.search(r'(\S+)\s*/',l1[c0-2:c1-1]) if c0>0 else None
            l2=l2[c0-2:c1+2] if c0>0 else l2
            dt=re.search(DATE,l2)
            d['ids'].append(dict(key=npwp.group(1) if npwp else '',npwp=npwp.group(1) if npwp else '',akta=akta.group(1) if akta else '',tgl=dt.group(0) if dt else ''))
        peng={}; cur=None
        for m in re.finditer(r'(\d+ - .+?) / (\d{2} [A-Z][a-z]+ \d{4})|^\s+Pemilik\s*\n(\S.+?)\s{2,}(\d{6,16})\s{2,}.*\n(?:\s*\n)?Alamat.*\n(?:\s*\n)?(\S.+?)(?:\s{2,}|$)',t,re.M):
            if m.group(1): cur=todate(m.group(2)); continue
            nik=m.group(4); e=dict(nama=m.group(3).strip(),nik=nik,alamat=m.group(5).strip(),upd=cur or datetime.datetime(1900,1,1))
            if nik not in peng or e['upd']>peng[nik]['upd']: peng[nik]=e
        d['pengurus']=list(peng.values())
    else:
        for m in re.finditer(r'^(.*NIK /.*)\n\s+(\d{16})(?:\s+(\d{15,16}))?\s+(\d{2} [A-Z][a-z]+ \d{4})',t,re.M):
            npwp=m.group(3) or ''
            if set(npwp)<={'0'}: npwp=''   # blank or all-zero NPWP = not reported
            cols=re.split(r'\s{2,}',m.group(1).strip())
            pel=re.sub(r'\s*/\s*$','',cols[-1]).strip()
            d['ids'].append(dict(nama=cols[0].strip(),nik=m.group(2),npwp=npwp,tgl=m.group(4),pelapor=pel,alamat=address(t,m.end())))
        d['pengurus']=[]
    facs=[]
    for pi,pg in enumerate(pages,1):
        for m in re.finditer(r'^Kredit/Pembiayaan\s*\n',pg,re.M):
            blk=pg[m.end():]; e=blk.find('\nAgunan'); blk=blk[:e if e>0 else len(blk)]
            hdr=re.search(r'Pelapor.*\n\s*\n?\s*(\d+ - .+?)\s{2,}(.+?)\s{2,}(Rp [\d.,]+)\s{2,}(.+)',blk)
            rows=re.findall(r'^(?:Tunggakan)?\s+((?:\d+\s+\d+\s+){2,}\d+\s+\d+)\s*$',blk,re.M)
            pairs=[]
            for r in rows:
                n=[int(x) for x in r.split()]; pairs+=list(zip(n[0::2],n[1::2]))
            last12=[p[0] for p in pairs[-12:]]
            akhir=field(blk,'Tanggal Akad Akhir',True); awal=field(blk,'Tanggal Akad Awal',True)
            mu,jt=todate(field(blk,'Tanggal Mulai',True)),todate(field(blk,'Tanggal Jatuh Tempo',True))
            kq=field(blk,'Kualitas'); kn=int(kq[0]) if kq[:1].isdigit() else None
            pr=field(blk,'Suku Bunga/Imbalan').replace('%','').strip()
            facs.append(dict(page=pi,bank=re.sub(r'^\d+ - ','',hdr.group(1)) if hdr else '',
                out=money(hdr.group(3)) if hdr else None,kondisi=field(blk,'Kondisi'),
                plafon=money(field(blk,'Plafon')),pricing=float(pr.replace(',','.'))/100 if pr else None,
                guna=field(blk,'Jenis Penggunaan'),jenis='Kredit/Pembiayaan - '+field(blk,'Jenis Kredit/Pembiayaan'),
                akad=todate(akhir or awal),jt=jt,tenor=(jt.year-mu.year)*12+(jt.month-mu.month) if mu and jt else None,
                kolw=max(last12) if last12 else kn,koln=kn,
                restr='Ya' if field(blk,'Frekuensi Restrukturisasi') not in ('','0') else 'Tidak',rke=int(field(blk,'Frekuensi Restrukturisasi') or 0),
                review=not (akhir or awal)))
    d['active']=[f for f in facs if f['kondisi']=='Fasilitas Aktif']
    rb=re.search(r'^Baki Debet\s+(.+)$',t,re.M)
    d['ringkasan']=money(rb.group(1).split()[-1]) if rb else None
    return d
def nname(x): return re.sub(r'[^A-Z0-9]','',(x or '').upper())
def naddr(x): return ' '.join(sorted(str(int(t)) if t.isdigit() else t for t in re.findall(r'[A-Z]+|\d+',(x or '').upper())))
def norm(x): return re.sub(r'\s+',' ',x or '').strip().lower()
def group_ids(d):
    """FR-RUL-3: one group per distinct identity. Individual: same NIK and DOB, and NPWP equal or not reported.
    Business: same NPWP. Each group keeps the lenders (Pelapor) that reported it."""
    groups=[]
    for i in d['ids']:
        if d['business']: same=lambda g: g['npwp']==i['npwp']
        else: same=lambda g: (g['nik']==i['nik'] and g['tgl']==i['tgl'] and nname(g['nama'])==nname(i['nama'])
                              and (not g['npwps'] or not i['npwp'] or i['npwp'] in g['npwps']))   # D3-3: split on name, NIK, NPWP, DOB; not on address
        g=next((g for g in groups if same(g)),None)
        if g is None: g=dict(i,pelapor=set(),npwps=[],alamats=[]); groups.append(g)
        if i.get('alamat') and naddr(i['alamat']) not in [naddr(x) for x in g['alamats']]: g['alamats'].append(i['alamat'])
        if i.get('npwp') and i['npwp'] not in g['npwps']: g['npwps'].append(i['npwp'])
        if i.get('pelapor'): g['pelapor'].add(norm(i['pelapor']))
    return groups
def write(d,path):
    wb=openpyxl.Workbook(); wb.remove(wb.active)
    kind='bh' if d['business'] else 'ind'
    ids=group_ids(d)
    ids=ids or [dict(nik='',npwp='',tgl='',akta='',pelapor=set())]
    def owner(f):
        # match the facility's lender to the identity blocks it reported; the PDF can cut long names, so a prefix match counts
        b=norm(f['bank'])
        hit={k for k,g in enumerate(ids) for p in g['pelapor'] if p==b or p.startswith(b) or b.startswith(p)}
        return hit.pop() if len(hit)==1 else 0
    for k,idn in enumerate(ids):
        title=('SLIK BadanHukum' if kind=='bh' else 'SLIK Individu')+('' if k==0 else f' ({k+1})')
        ws=wb.create_sheet(title)
        act=[f for f in d['active'] if owner(f)==k]
        P=max(1,len(d['pengurus'])); N=max(1,len(act))
        s0=build(ws,kind,N=N,P=P)
        ws.column_dimensions['H'].width=38; ws.column_dimensions['C'].width=34
        ws['D5']=idn.get('nama') or d['nama']
        if kind=='bh':
            ws['D6']=idn.get('akta',''); ws['D7']=idn.get('npwp',''); ws['D8']=todate(idn.get('tgl',''))
            for i,p in enumerate(d['pengurus']):
                ws.cell(12+i,3,p['nama']); ws.cell(12+i,4,p['nik']); ws.cell(12+i,6,p['alamat'])
        else:
            ws['D6']=idn.get('nik',''); ws['D7']=' / '.join(idn.get('npwps',[])); ws['D8']=todate(idn.get('tgl',''))
            al=idn.get('alamats',[]); ws['D9']='\n'.join(f'{n+1}. {x}' for n,x in enumerate(al)) if len(al)>1 else (al[0] if al else '')
            ws.row_dimensions[9].height=max(36,15*sum(-(-(len(x)+4)//85) for x in al)+8)
        tot=sum(f['out'] or 0 for f in act)
        ws['J6']=len({f['bank'] for f in act}); ws['M6']=f'=E{s0+2+N}'
        ws['J8']=max([f['kolw'] for f in act if f['kolw']],default=None) or '-'
        ws['M8']='Ya' if any(f['restr']=='Ya' for f in act) else 'Tidak'
        for i,f in enumerate(act):
            r=s0+2+i
            vals=[f['bank'],f['plafon'],f['out'],f['pricing'],f['guna'],f['jenis'],f['akad'],f['jt'],f['tenor'],f['kolw'],f['koln'],f['restr'],f['rke'],None,f['page']]
            for j,v in enumerate(vals): ws.cell(r,3+j,v)
            if f['review']: ws.cell(r,9).fill=PatternFill('solid',fgColor='FFF6DB')
        if not act: ws.cell(s0+2,3,'Tidak ada fasilitas aktif')
        grand=sum(f['out'] or 0 for f in d['active'])
        chk='Cocok' if d['ringkasan'] is not None and grand==d['ringkasan'] else ('-' if d['ringkasan'] is None else 'Selisih')
        ws.cell(s0+2+N+2,2).value=f'Cek Total Outstanding vs Baki Debet Ringkasan Fasilitas: {chk}'
        warn=[]
        if len(ids)>1: warn.append(f'iDeb ini memuat {len(ids)} identitas berbeda (nama/NIK/NPWP/tanggal lahir). Sheet ini identitas ke-{k+1}; pastikan apakah orang yang sama.')
        if len(idn.get('alamats',[]))>1:
            ws['D9'].fill=PatternFill('solid',fgColor='FFF6DB')
            warn.append(f'Pelapor melaporkan {len(idn["alamats"])} alamat berbeda untuk identitas ini. Mohon cek manual.')
        for w,txt in enumerate(warn): ws.cell(s0+2+N+3+w,2).value='Perhatian: '+txt
    wb.save(path)
    return len(d['active']),d['ringkasan'],len(ids),len(d['pengurus'])
if __name__=='__main__':
    src,dst,day=sys.argv[1],sys.argv[2],sys.argv[3]
    for f in sorted(glob.glob(os.path.join(src,'*.txt'))):
        d=parse(open(f).read())
        safe=re.sub(r'[^A-Za-z0-9]+','_',d['nama'] or os.path.basename(f)[:-4]).strip('_')
        print(os.path.basename(f),write(d,os.path.join(dst,f'RekapSLIK_{safe}_{day}.xlsx')))
