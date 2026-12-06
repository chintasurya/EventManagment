import os,re
T={'cpr':('CPR &amp; FIRST AID','Skills that save lives'),'heart':('HEART HEALTH','Care for the heart that cares for you'),
'cancer':('CANCER CARE','Support, screening and survivorship'),'diabetes':('DIABETES CARE','Live well with diabetes'),
'maternity':('MATERNITY &amp; FAMILY','Ready for your new arrival'),'mind':('MIND &amp; WELLBEING','Small practices, big difference'),
'ai':('AI IN HEALTHCARE','Learn what is next in care'),'nursing':('NURSING &amp; LEADERSHIP','Grow your practice'),
'kids':("CHILDREN'S HEALTH",'Healthy kids, happy families'),'nutrition':('NUTRITION','Good food, good health'),
'blood':('BLOOD DONATION','One donation, many lives'),'conference':('CONFERENCES','Learn from leading experts'),
'class':('CLASSES','Learn something new'),'community':('COMMUNITY','Better health together')}
os.makedirs('email',exist_ok=True)
for k,(lab,tag) in T.items():
    s=open(k+'.svg').read()
    words=tag.split(' '); lines=[];cur=''
    for w in words:
        if len(cur+' '+w)>18 and cur: lines.append(cur); cur=w
        else: cur=(cur+' '+w).strip()
    lines.append(cur)
    tspans=''.join(f'<tspan x="70" dy="{0 if i==0 else 70}">{l}</tspan>' for i,l in enumerate(lines))
    txt=f'''<rect x="70" y="120" width="64" height="8" rx="4" fill="#fff" opacity=".9"/>
<text x="70" y="180" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="30" letter-spacing="4" fill="#fff" opacity=".92">{lab}</text>
<text x="70" y="262" font-family="Arial, Helvetica, sans-serif" font-weight="700" font-size="60" fill="#fff">{tspans}</text>'''
    open(f'email/{k}.svg','w').write(s.replace('</svg>',txt+'</svg>'))
