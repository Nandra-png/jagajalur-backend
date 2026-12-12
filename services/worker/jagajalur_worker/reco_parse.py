"""Parser teks rekomendasi VAR MAGMA -> komponen geometri berlabel.
Tidak menafsirkan bahaya: hanya mengekstrak jarak/arah/sungai yang tertulis."""
import re, html

DIR16 = {
 'utara':0,'utara timur laut':22.5,'timur laut':45,'timur timur laut':67.5,'timur':90,
 'timur tenggara':112.5,'tenggara':135,'selatan tenggara':157.5,'selatan':180,
 'selatan barat daya':202.5,'barat daya':225,'barat barat daya':247.5,'barat':270,
 'barat barat laut':292.5,'barat laut':315,'utara barat laut':337.5}
# nama arah dinormalkan: 'baratlaut'->'barat laut'
def norm_dir(s):
    s=s.lower().replace('baratlaut','barat laut').replace('baratdaya','barat daya').replace('timurlaut','timur laut')
    s=re.sub(r'[^a-z ]',' ',s); return re.sub(r'\s+',' ',s).strip()
DIR_RE = '|'.join(sorted((re.escape(k) for k in DIR16), key=len, reverse=True))
NUM = r'(\d+(?:[.,]\d+)?)'
def num(x): return float(x.replace(',','.'))
def dist_km(n,unit):
    v=num(n); return v/1000 if unit.lower().startswith('m') and not unit.lower().startswith('km') else v

def clean(t): return html.unescape(re.sub(r'\s+',' ',t or '')).strip()

def arc(names):
    """daftar arah -> (from,to) derajat, tiap arah +-22.5 (8 arah) atau +-11.25 (16 arah); rentang 'A - B' = busur terpendek."""
    angs=[DIR16[n] for n in names]
    half=lambda n: 11.25 if len(n.split())==3 or n in('utara timur laut',) else 22.5
    if len(angs)==1:
        a=angs[0]; h=half(names[0]); return [((a-h)%360,(a+h)%360)]
    # gabungan berurutan: ambil busur terpendek yang memuat semua titik
    a,b=angs[0],angs[-1]
    d=(b-a)%360
    if d>180: a,b=b,a; d=360-d
    return [((a-22.5)%360,(a+d+22.5)%360)]

def parse(text):
    t=clean(text); low=t.lower().replace('baratlaut','barat laut').replace('baratdaya','barat daya').replace('timurlaut','timur laut')
    low=re.sub(r'(?<=[a-z])-(?=[a-z])',' - ',low)
    low=re.sub(r'\bs\. ?','sungai ',low)
    out={'radius_km':None,'sectors':[],'rivers':[],'lahar':{'mention':False,'rain_condition':None,'rivers':[],'places':[],'generic_upstream':False},'unparsed':[],'confidence':0.0}
    # radius
    m=re.search(r'radius(?: radial)?\s*'+NUM+r'\s*(km|kilometer|meter|m)\b',low)
    if m: out['radius_km']=dist_km(m.group(1),m.group(2))
    # sektor: pola "<jarak> sektor <arah...>" atau "sektor(al)? ... <arah> ... sejauh/berjarak/sampai ... <jarak>"
    for m in re.finditer(r'(?:'+NUM+r'\s*(km|meter)\s*(?:untuk\s*)?sektor(?:al)?\s*((?:(?:'+DIR_RE+r')(?:\s*(?:dan|-|,)\s*)?)+))',low):
        names=[n for n in re.findall(DIR_RE,m.group(3))]
        out['sectors'].append({'dirs':names,'arcs':arc(names),'km':dist_km(m.group(1),m.group(2)),'src':m.group(0)})
    for m in re.finditer(r'sektor(?:al)?[^.;]{0,60}?((?:(?:'+DIR_RE+r')(?:\s*(?:dan|-|,)\s*)?)+)[^.;\d]{0,40}?(?:sejauh|berjarak|sampai garis pantai|hingga)\s*'+NUM+r'\s*(km|meter)',low):
        names=re.findall(DIR_RE,m.group(1))
        if names and not any(s['src'] in m.group(0) or m.group(0) in s['src'] for s in out['sectors']):
            out['sectors'].append({'dirs':names,'arcs':arc(names),'km':dist_km(m.group(2),m.group(3)),'src':m.group(0)})
    for m in re.finditer(r'sejauh\s*'+NUM+r'\s*(km|meter)\s*ke sektor\s*((?:(?:'+DIR_RE+r')(?:\s*(?:dan|-|,)\s*)?)+)',low):
        names=re.findall(DIR_RE,m.group(3)); out['sectors'].append({'dirs':names,'arcs':arc(names),'km':dist_km(m.group(1),m.group(2)),'src':m.group(0)})
    for m in re.finditer(r'(?:berjarak|sejauh)\s*'+NUM+r'\s*(km|meter)\s*ke arah[^.;]{0,40}?bagian\s*('+DIR_RE+r')',low):
        n=[m.group(3)]; out['sectors'].append({'dirs':n,'arcs':arc(n),'km':dist_km(m.group(1),m.group(2)),'src':m.group(0)})
    # sungai bernama dengan jarak: "sepanjang Besuk Kobokan, sejauh 13 km", "Sungai Boyong sejauh maksimal 5 km", "Sungai Bedog, Krasak, Bebeng sejauh maksimal 7 km"
    for m in re.finditer(r'(?:sungai|besuk|kali)\s+([a-z][a-z ,]+?)\s*,?\s*sejauh(?: maksimal)?\s*'+NUM+r'\s*(km|meter)',low):
        names=[x.strip() for x in re.split(r',| dan ',m.group(1)) if x.strip()]
        pre=low[max(0,m.start()-5):m.start()+6]
        prefix='besuk ' if 'besuk' in m.group(0)[:6] else ''
        for n in names: out['rivers'].append({'name':(prefix+n).strip(),'max_km':dist_km(m.group(2),m.group(3)),'buffer_m':None,'src':m.group(0)})
    for m in re.finditer(r'dan sungai\s+([a-z]+)\s+'+NUM+r'\s*(km)',low):
        out['rivers'].append({'name':m.group(1),'max_km':num(m.group(2)),'buffer_m':None,'src':m.group(0)})
    m=re.search(r'sepanjang\s+(besuk [a-z]+|sungai [a-z]+|kali [a-z]+)\s*,?\s*sejauh\s*'+NUM+r'\s*(km)',low)
    if m and not any(r['name']==m.group(1) for r in out['rivers']):
        out['rivers'].append({'name':m.group(1),'max_km':num(m.group(2)),'buffer_m':None,'src':m.group(0)})
    m=re.search(r'jarak\s*'+NUM+r'\s*meter dari tepi sungai[^.]*?sepanjang\s+(besuk [a-z]+|sungai [a-z]+)',low)
    if m:
        for r in out['rivers']:
            if r['name']==m.group(2): r['buffer_m']=num(m.group(1))
        m2=re.search(r'hingga jarak\s*'+NUM+r'\s*km',low[m.start():m.start()+300])
        for r in out['rivers']:
            if r['name']==m.group(2) and m2: r['corridor_to_km']=num(m2.group(1))
    # lahar
    if 'lahar' in low:
        L=out['lahar']; L['mention']=True
        c=re.search(r'(terutama (?:pada|di saat|saat|ketika) musim hujan|terutama saat terjadi hujan|jika terjadi hujan[^.,;]*|pada musim hujan|saat musim hujan|ketika musim hujan)',low)
        L['rain_condition']=re.split(r' terutama daerah',c.group(1))[0] if c else None
        L['generic_upstream']=bool(re.search(r'sungai[- ]sungai (?:yang )?berhulu|sungai yang berhulu|aliran sungai/lembah yang berhulu|bantaran sungai',low))
        m=re.search(r'sungai yang perlu diwaspadai[^:]*?adalah ([^.]+)',low)
        if m: L['rivers']=[x.strip() for x in re.split(r',| dan ',m.group(1)) if x.strip() and len(x.split())<=4]
        m=re.search(r'terutama (?:sepanjang|daerah) ([^.]+)',low)
        if m:
            items=[x.strip() for x in re.split(r',| dan |serta',m.group(1)) if x.strip() and len(x.split())<=4]
            if 'daerah' in m.group(0): L['places']=items
            else: L['rivers']=L['rivers'] or items
    # bagian berjarak yang tidak tertangkap
    used=' '.join([s['src'] for s in out['sectors']]+[r['src'] for r in out['rivers']])
    for r in out['rivers']:
        if r.get('buffer_m'): used+=' %d meter'%r['buffer_m']
        if r.get('corridor_to_km'): used+=' jarak %g km'%r['corridor_to_km']
    radii=list(re.finditer(r'radius(?: radial)?\s*'+NUM+r'\s*(km|kilometer|meter|m)\b',low))
    for rm in radii[1:]:
        km=dist_km(rm.group(1),rm.group(2))
        if any(abs(sx['km']-km)<1e-9 for sx in out['sectors']): continue
        if out['radius_km'] is None or abs(km-out['radius_km'])>1e-9:
            frag=re.search(r'.{0,60}'+re.escape(rm.group(0)),low[:rm.end()])
            if frag and not any(frag.group(0)[-30:] in x['src'] for x in out['sectors']): out['unparsed'].append(frag.group(0))
    for m in re.finditer(NUM+r'\s*(km|kilometer|meter)\b',low):
        frag=low[max(0,m.start()-60):m.end()]
        if out['radius_km'] is not None and re.search(r'radius(?: radial)?\s*$',low[max(0,m.start()-16):m.start()]): continue
        if m.group(0) in used or ('jarak '+m.group(0)) in used: continue
        if 'tinggi' in frag or 'kolom' in frag or 'di atas' in low[m.end():m.end()+12]: continue
        out['unparsed'].append(frag.strip())
    comps=(out['radius_km'] is not None)+len(out['sectors'])+len(out['rivers'])
    out['confidence']= 0.0 if comps==0 else (1.0 if not out['unparsed'] else 0.6)
    return out
