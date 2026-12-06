import json
W,H=1200,500
heart='M200 330 C 60 240 40 140 110 100 C 160 72 195 110 200 135 C 205 110 240 72 290 100 C 360 140 340 240 200 330 Z'
def ecg(y=200,x0=40,x1=360,c='#fff',w=14):
    return f'<polyline points="{x0},{y} 130,{y} 155,{y-40} 180,{y+60} 210,{y-110} 240,{y+40} 260,{y} {x1},{y}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round"/>'
def person(x,y,s=1,c='#fff',o=1):
    return f'<g transform="translate({x},{y}) scale({s})" opacity="{o}"><circle cx="0" cy="-60" r="34" fill="{c}"/><path d="M-62 40 C -62 -10 -32 -22 0 -22 C 32 -22 62 -10 62 40 Z" fill="{c}"/></g>'
ICONS={
'cpr': f'''<path d="{heart}" fill="#fff"/>{ecg(195,30,370,'#c8102e',16)}
 <g transform="translate(300,70)"><circle r="54" fill="#ffd23f"/><path d="M8 -34 L-20 6 L0 6 L-8 36 L22 -6 L2 -6 Z" fill="#c8102e"/></g>
 <g transform="translate(70,300)"><rect x="-38" y="-12" width="76" height="24" rx="6" fill="#fff" opacity=".9"/><rect x="-12" y="-38" width="24" height="76" rx="6" fill="#fff" opacity=".9"/></g>''',
'heart': f'''<path d="{heart}" fill="#fff"/>{ecg(200,60,340,'#b0003a',12)}
 <path d="M300 60 C 360 60 370 140 330 180 M300 60 C 250 60 240 140 280 180" fill="none" stroke="#ffd6de" stroke-width="10" stroke-linecap="round"/>
 <path d="M305 180 C 305 260 380 280 380 330" fill="none" stroke="#ffd6de" stroke-width="10" stroke-linecap="round"/><circle cx="380" cy="345" r="22" fill="#ffd6de"/>''',
'cancer': '''<path d="M200 70 C 150 70 130 120 150 170 L 250 340 L 290 310 L 210 190 C 250 130 260 70 200 70 Z" fill="#fff"/>
 <path d="M200 70 C 250 70 270 120 250 170 L 150 340 L 110 310 L 190 190 C 150 130 140 70 200 70 Z" fill="#ffd1e6"/>
 <path d="M200 110 C 180 110 175 140 190 160 L 200 175 L 210 160 C 225 140 220 110 200 110 Z" fill="#c2457f"/>
 <circle cx="330" cy="90" r="16" fill="#fff" opacity=".7"/><circle cx="70" cy="120" r="10" fill="#fff" opacity=".6"/><circle cx="340" cy="250" r="8" fill="#fff" opacity=".6"/>''',
'diabetes': '''<path d="M150 60 C 150 60 60 170 60 230 C 60 290 105 330 150 330 C 195 330 240 290 240 230 C 240 170 150 60 150 60 Z" fill="#fff"/>
 <path d="M110 240 C 110 270 130 290 155 292" fill="none" stroke="#9fdcf7" stroke-width="12" stroke-linecap="round"/>
 <g transform="translate(270,120)"><rect x="0" y="0" width="110" height="180" rx="22" fill="#e8f7fe"/><rect x="16" y="20" width="78" height="56" rx="8" fill="#0b5ea8"/>
 <text x="55" y="60" font-family="Arial" font-weight="700" font-size="30" fill="#fff" text-anchor="middle">108</text><circle cx="55" cy="125" r="22" fill="#3cc2f0"/></g>''',
'maternity': '''<g fill="#fff"><ellipse cx="130" cy="230" rx="52" ry="80"/><circle cx="92" cy="128" r="14"/><circle cx="118" cy="116" r="13"/><circle cx="144" cy="116" r="12"/><circle cx="166" cy="126" r="11"/><circle cx="182" cy="144" r="10"/></g>
 <g fill="#ffe6c7" transform="translate(150,-40)"><ellipse cx="130" cy="230" rx="44" ry="68"/><circle cx="98" cy="144" r="12"/><circle cx="120" cy="134" r="11"/><circle cx="142" cy="134" r="10"/><circle cx="160" cy="142" r="9"/><circle cx="174" cy="157" r="8"/></g>
 <path d="M320 300 C 290 280 285 255 300 245 C 310 238 318 245 320 252 C 322 245 330 238 340 245 C 355 255 350 280 320 300 Z" fill="#fff"/>''',
'mind': '''<g fill="#fff"><ellipse cx="200" cy="220" rx="40" ry="110"/></g>
 <g fill="#d9f5f1"><ellipse cx="200" cy="220" rx="36" ry="100" transform="rotate(-35 200 300)"/><ellipse cx="200" cy="220" rx="36" ry="100" transform="rotate(35 200 300)"/></g>
 <g fill="#b8ece4" opacity=".9"><ellipse cx="200" cy="230" rx="30" ry="90" transform="rotate(-68 200 310)"/><ellipse cx="200" cy="230" rx="30" ry="90" transform="rotate(68 200 310)"/></g>
 <path d="M60 330 C 120 300 280 300 340 330" fill="none" stroke="#fff" stroke-width="10" stroke-linecap="round"/><circle cx="200" cy="80" r="16" fill="#fff" opacity=".8"/>''',
'ai': '''<g stroke="#7fe7ff" stroke-width="5" opacity=".9"><line x1="70" y1="90" x2="200" y2="200"/><line x1="70" y1="200" x2="200" y2="200"/><line x1="70" y1="310" x2="200" y2="200"/><line x1="200" y1="200" x2="330" y2="110"/><line x1="200" y1="200" x2="330" y2="290"/><line x1="70" y1="90" x2="200" y2="80"/><line x1="200" y1="80" x2="330" y2="110"/><line x1="70" y1="310" x2="200" y2="320"/><line x1="200" y1="320" x2="330" y2="290"/></g>
 <g fill="#fff"><circle cx="70" cy="90" r="20"/><circle cx="70" cy="200" r="20"/><circle cx="70" cy="310" r="20"/><circle cx="200" cy="80" r="18"/><circle cx="200" cy="320" r="18"/><circle cx="330" cy="110" r="20"/><circle cx="330" cy="290" r="20"/></g>
 <rect x="150" y="150" width="100" height="100" rx="18" fill="#7fe7ff"/><text x="200" y="214" font-family="Arial" font-weight="700" font-size="40" fill="#1f1b4d" text-anchor="middle">AI</text>''',
'nursing': '''<rect x="90" y="70" width="190" height="260" rx="20" fill="#fff"/><rect x="140" y="50" width="90" height="44" rx="12" fill="#bfe9ea"/>
 <g fill="#2fa4a9"><rect x="120" y="130" width="130" height="14" rx="7"/><rect x="120" y="170" width="100" height="14" rx="7"/><rect x="120" y="210" width="120" height="14" rx="7"/><rect x="120" y="250" width="80" height="14" rx="7"/></g>
 <g transform="translate(320,260)"><circle r="62" fill="#ffd166"/><rect x="-14" y="-40" width="28" height="80" rx="6" fill="#0e4d64"/><rect x="-40" y="-14" width="80" height="28" rx="6" fill="#0e4d64"/></g>''',
'kids': '''<g><ellipse cx="120" cy="140" rx="60" ry="74" fill="#ffd166"/><path d="M120 214 C 110 260 140 290 120 340" fill="none" stroke="#fff" stroke-width="5"/>
 <ellipse cx="230" cy="110" rx="52" ry="64" fill="#ef476f"/><path d="M230 174 C 240 220 210 260 230 330" fill="none" stroke="#fff" stroke-width="5"/></g>
 <g fill="#fff"><rect x="250" y="250" width="80" height="80" rx="12"/><rect x="290" y="190" width="70" height="70" rx="12" opacity=".85"/></g>
 <path d="M330 60 L342 92 L376 94 L350 114 L360 146 L330 128 L300 146 L310 114 L284 94 L318 92 Z" fill="#fff"/>''',
'nutrition': '''<path d="M170 120 C 100 100 60 160 70 230 C 80 300 130 340 170 320 C 210 340 260 300 270 230 C 280 160 240 100 170 120 Z" fill="#fff"/>
 <path d="M170 120 C 165 90 175 70 190 55" fill="none" stroke="#6b4f2a" stroke-width="10" stroke-linecap="round"/><path d="M185 80 C 215 50 255 60 260 80 C 230 100 200 95 185 80 Z" fill="#d6f5a8"/>
 <g transform="translate(310,180) rotate(30)"><path d="M0 -10 L 26 150 L -26 150 Z" transform="rotate(180 0 70)" fill="#ffb347"/><path d="M-6 -20 C -20 -50 -10 -60 0 -40 C 10 -60 20 -50 6 -20" fill="#d6f5a8"/></g>''',
'blood': '''<path d="M150 50 C 150 50 50 180 50 245 C 50 305 95 340 150 340 C 205 340 250 305 250 245 C 250 180 150 50 150 50 Z" fill="#fff"/>
 <path d="M300 150 C 300 150 250 215 250 250 C 250 280 272 300 300 300 C 328 300 350 280 350 250 C 350 215 300 150 300 150 Z" fill="#ffd3d6"/>
 <g transform="translate(150,250)"><rect x="-12" y="-40" width="24" height="80" rx="5" fill="#e63946"/><rect x="-40" y="-12" width="80" height="24" rx="5" fill="#e63946"/></g>''',
'conference': '''<path d="M200 30 L 80 330 L 320 330 Z" fill="#fff" opacity=".18"/><circle cx="200" cy="30" r="16" fill="#ffd166"/>
 <rect x="140" y="170" width="120" height="110" rx="10" fill="#fff"/><rect x="125" y="160" width="150" height="22" rx="8" fill="#ffd166"/><rect x="192" y="120" width="16" height="44" rx="6" fill="#fff"/><circle cx="200" cy="112" r="14" fill="#fff"/>'''
 + person(70,370,.8,'#fff',.75)+person(160,385,.8,'#fff',.9)+person(250,385,.8,'#fff',.9)+person(340,370,.8,'#fff',.75),
'class': '''<path d="M200 120 C 150 90 90 90 50 105 L 50 320 C 90 305 150 305 200 335 Z" fill="#fff"/><path d="M200 120 C 250 90 310 90 350 105 L 350 320 C 310 305 250 305 200 335 Z" fill="#e6e9ff"/>
 <g stroke="#6a7bff" stroke-width="8" stroke-linecap="round"><line x1="85" y1="160" x2="165" y2="150"/><line x1="85" y1="195" x2="165" y2="187"/><line x1="85" y1="230" x2="150" y2="224"/><line x1="235" y1="150" x2="315" y2="160"/><line x1="235" y1="187" x2="315" y2="195"/></g>
 <g transform="translate(320,60) rotate(40)"><rect x="-12" y="0" width="24" height="120" rx="4" fill="#ffd166"/><path d="M-12 120 L 0 150 L 12 120 Z" fill="#fff"/><rect x="-12" y="-14" width="24" height="16" rx="4" fill="#ef476f"/></g>''',
'community': person(110,250,1.1,'#fff',.85)+person(290,250,1.1,'#fff',.85)+person(200,290,1.3,'#fff',1)+'''<path d="M200 70 C 180 55 160 60 160 80 C 160 100 200 120 200 120 C 200 120 240 100 240 80 C 240 60 220 55 200 70 Z" fill="#ffe08a"/>''',
}
PAL={'cpr':('#8f0c22','#e63946'),'heart':('#7a0a2e','#e85d75'),'cancer':('#5e1f61','#d45d98'),'diabetes':('#083d77','#2fa8d8'),
'maternity':('#b5543b','#f2a65a'),'mind':('#3b3486','#3fb6a8'),'ai':('#14113a','#4b3fd8'),'nursing':('#0b3c4f','#25949a'),
'kids':('#1e5fbf','#3fbf9f'),'nutrition':('#1f6038','#8cc84b'),'blood':('#6e0814','#d62839'),'conference':('#2b1b5a','#b0004f'),
'class':('#1d2763','#5b6cf0'),'community':('#c4521f','#f2a33a')}
for k,(a,b) in PAL.items():
    dots=''.join(f'<circle cx="{x}" cy="{y}" r="3" fill="#fff" opacity=".14"/>' for x in range(40,620,36) for y in range(40,470,36))
    svg=f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>
<radialGradient id="r" cx=".78" cy=".45" r=".5"><stop offset="0" stop-color="#fff" stop-opacity=".28"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient></defs>
<rect width="{W}" height="{H}" fill="url(#g)"/>{dots}<rect width="{W}" height="{H}" fill="url(#r)"/>
<circle cx="1120" cy="-30" r="190" fill="#fff" opacity=".08"/><circle cx="-40" cy="520" r="230" fill="#fff" opacity=".07"/><circle cx="560" cy="80" r="60" fill="#fff" opacity=".06"/>
<path d="M0 430 C 200 380 400 480 600 440 C 800 400 1000 470 1200 420 L1200 500 L0 500 Z" fill="#fff" opacity=".10"/>
<circle cx="900" cy="245" r="215" fill="#fff" opacity=".10"/>
<g transform="translate(700,45)">{ICONS[k]}</g></svg>'''
    open(f'{k}.svg','w').write(svg)
print(len(PAL))
