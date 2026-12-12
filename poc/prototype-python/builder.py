import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter as L
F='Aptos Narrow'
NAVY='1F3864'; TEAL='2E75B6'; LIGHT='EAF1FB'; GRID='D0D7E2'; ZEBRA='F7F9FC'; GREY='595959'
thin=Side(style='thin',color=GRID)
def build(ws,kind,N=5,P=3):
    box=Border(left=thin,right=thin,top=thin,bottom=thin)
    def fill(c): return PatternFill('solid',fgColor=c)
    widths={'A':2,'B':6,'C':30,'D':16,'E':18,'F':10,'G':16,'H':18,'I':16,'J':16,'K':11,'L':12,'M':12,'N':17,'O':12,'P':26,'Q':12,'R':2}
    for k,v in widths.items(): ws.column_dimensions[k].width=v
    ws.sheet_view.showGridLines=False
    def put(rng,val=None,font=None,fl=None,al=None,border=True,fmt=None):
        ws.merge_cells(rng) if ':' in rng else None
        first=rng.split(':')[0]; c=ws[first]
        if val is not None: c.value=val
        cells=[x for row in ws[rng] for x in row] if ':' in rng else [c]
        for x in cells:
            if font: x.font=font
            if fl: x.fill=fill(fl)
            if al: x.alignment=al
            if border: x.border=box
            if fmt: x.number_format=fmt
        return c
    left=Alignment(horizontal='left',vertical='center',indent=1)
    center=Alignment(horizontal='center',vertical='center',wrap_text=True)
    # Title
    ws.row_dimensions[2].height=34
    put('B2:Q2','REKAP SLIK  |  '+('BADAN HUKUM' if kind=='bh' else 'INDIVIDU'),Font(name=F,size=16,bold=True,color='FFFFFF'),NAVY,Alignment(horizontal='left',vertical='center',indent=1),border=False)
    ws.row_dimensions[3].height=8
    # Section headers
    def section(rng,text,row):
        ws.row_dimensions[row].height=22
        put(rng,text,Font(name=F,size=11,bold=True,color=TEAL),None,Alignment(horizontal='left',vertical='bottom'),border=False)
        for x in [c for r in ws[rng] for c in r]:
            x.border=Border(bottom=Side(style='medium',color=TEAL))
    section('B4:H4','DATA DEBITUR',4); section('J4:Q4','RINGKASAN',4)
    # Data debitur
    for i,lab in enumerate(['Nama','Nomor Akta','NPWP','Tanggal Berdiri'] if kind=='bh' else ['Nama','NIK','NPWP','Tanggal Lahir']):
        r=5+i; ws.row_dimensions[r].height=22
        put(f'B{r}:C{r}',lab,Font(name=F,size=11,color=GREY),LIGHT,left)
        put(f'D{r}:H{r}',None,Font(name=F,size=11,bold=True),None,left,fmt='dd mmm yyyy' if lab in ('Tanggal Berdiri','Tanggal Lahir') else '@')
    if kind=='ind':
        ws.row_dimensions[9].height=36
        put('B9:C9','Alamat',Font(name=F,size=11,color=GREY),LIGHT,Alignment(horizontal='left',vertical='center',indent=1))
        put('D9:H9',None,Font(name=F,size=11,bold=True),None,Alignment(horizontal='left',vertical='center',indent=1,wrap_text=True),fmt='@')
    # KPI tiles 2x2
    tiles=[('J5:L5','J6:L6','Jumlah Kreditur','0'),('M5:Q5','M6:Q6','Total Outstanding','#,##0'),
           ('J7:L7','J8:L8','Kol Terburuk 12 Bulan','0'),('M7:Q7','M8:Q8','Flag Restrukturisasi','@')]
    for lab_r,val_r,lab,fmt in tiles:
        put(lab_r,lab,Font(name=F,size=10,color=GREY),LIGHT,Alignment(horizontal='left',vertical='bottom',indent=1))
        put(val_r,None,Font(name=F,size=14,bold=True,color=NAVY),LIGHT,Alignment(horizontal='left',vertical='center',indent=1),fmt=fmt)
    hdr_font=Font(name=F,size=11,bold=True,color='FFFFFF')
    s0=(12+P+1) if kind=='bh' else 11
    if kind=='bh':
        # Pengurus
        section('B10:Q10','PENGURUS',10)
        hdr_font=Font(name=F,size=11,bold=True,color='FFFFFF')
        ws.row_dimensions[11].height=24
        put('B11','No.',hdr_font,NAVY,center); put('C11','Nama',hdr_font,NAVY,center)
        put('D11:E11','NIK',hdr_font,NAVY,center); put('F11:Q11','Alamat',hdr_font,NAVY,center)
        for i in range(P):
            r=12+i; z=ZEBRA if i%2 else None
            put(f'B{r}',i+1,Font(name=F,size=11),z,center)
            put(f'C{r}',None,Font(name=F,size=11),z,left)
            put(f'D{r}:E{r}',None,Font(name=F,size=11),z,left,fmt='@')
            put(f'F{r}:Q{r}',None,Font(name=F,size=11),z,left)
    # Facilities
    section(f'B{s0}:Q{s0}','RINCIAN FASILITAS',s0)
    cols=['No.','Nama Bank','Plafond','Outstanding','Pricing','Kegunaan','Jenis Fasilitas','Tanggal Akad Termuda','Tanggal Jatuh Tempo','Tenor','Kol Terburuk','Kol Terkini','Flag Restrukturisasi','Restruktur Ke-','Jaminan','Halaman di SLIK']
    fmts=[None,'@','#,##0','#,##0','0.00%','@','@','dd mmm yyyy','dd mmm yyyy','0 "Bulan"','0','0','@','0','@','0']
    ws.row_dimensions[s0+1].height=36
    for j,h in enumerate(cols): put(f'{L(2+j)}{s0+1}',h,hdr_font,NAVY,center)
    for i in range(N):
        r=s0+2+i; z=ZEBRA if i%2 else None
        for j,f in enumerate(fmts):
            al=center if j in (0,4,7,8,9,10,11,12,13,15) else (Alignment(horizontal='right',vertical='center') if j in (2,3) else Alignment(horizontal='left',vertical='center',wrap_text=True))
            put(f'{L(2+j)}{r}',(i+1) if j==0 else None,Font(name=F,size=11),z,al,fmt=f)
    tr=s0+2+N
    ws.row_dimensions[tr].height=22
    put(f'B{tr}:C{tr}','Total',Font(name=F,size=11,bold=True),LIGHT,left)
    for col in 'DE':
        put(f'{col}{tr}',f'=SUM({col}{s0+2}:{col}{tr-1})',Font(name=F,size=11,bold=True),LIGHT,Alignment(horizontal='right',vertical='center'),fmt='#,##0;-#,##0;"-"')
    for col in 'FGHIJKLMNOPQ': put(f'{col}{tr}',None,None,LIGHT,None)
    ws.cell(row=tr+2,column=2,value=('Baris Pengurus dan Rincian Fasilitas' if kind=='bh' else 'Baris Rincian Fasilitas')+' bertambah sesuai jumlah data pada iDeb.').font=Font(name=F,size=9,italic=True,color=GREY)
    ws.page_setup.orientation='landscape'; ws.page_setup.fitToWidth=1; ws.page_setup.fitToHeight=0
    ws.sheet_properties.pageSetUpPr.fitToPage=True
    ws.print_area=f'A1:R{tr+2}'

    return s0
