import re, html
def strip(h): return html.unescape(re.sub(r'\s+',' ',re.sub(r'<[^>]+>',' ',h or ''))).strip()
def classify(judul):
    j=judul.lower()
    if 'relokasi' in j or 'huntap' in j: return 'pemeriksaan_relokasi'
    if 'tanggap darurat' in j: return 'tanggap_darurat'
    if 'tanggapan kejadian' in j or 'penyelidikan bencana' in j or 'gerakan tanah' in j or 'banjir bandang' in j: return 'tanggapan_kejadian'
    return 'lainnya'
HEAD=re.compile(r'^(\d+\.\s*)?(kesimpulan( dan rekomendasi( teknis)?)?|rekomendasi( teknis)?)$',re.I)
def items(rek_array):
    """Pecah array HTML rekomendasi -> daftar (section, seq, text). Butir 'rekomendasi' = elemen setelah judul Rekomendasi."""
    out=[]; section='pengantar'; seq=0
    for raw in rek_array:
        t=strip(raw)
        if not t: continue
        if HEAD.match(t):
            section='rekomendasi' if 'rekomendasi' in t.lower() and not t.lower().startswith('kesimpulan dan') else ('kesimpulan' if 'kesimpulan' in t.lower() else section)
            if t.lower().startswith('kesimpulan dan'): section='kesimpulan'
            continue
        if re.match(r'^(laporan ini bisa di ?unduh|demikian laporan)',t,re.I): section='penutup'
        seq+=1
        kind='penafian' if re.search(r'tidak memiliki kewenangan|hanya menyampaikan potret',t,re.I) else ('pengantar_butir' if t.endswith(':') else 'butir')
        out.append({'seq':seq,'section':section,'kind':kind,'text':t})
    return out
def coord_ok(lat,lon):
    return -11.5<=lat<=6.5 and 94.5<=lon<=141.5
