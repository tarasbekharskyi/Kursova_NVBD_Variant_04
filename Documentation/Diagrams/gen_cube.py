# Схеми OLAP-куба ExcursionsCube, побудовані безпосередньо з ExcursionsCube.asdatabase
import subprocess, html, warnings, xml.etree.ElementTree as ET
warnings.filterwarnings('ignore')
esc = lambda s: html.escape(str(s))
F = 'fontname="DejaVu Sans"'
SRC = '/home/claude/cube/cube.xml'
r = ET.parse(SRC).getroot()
ln = lambda e: e.tag.split('}')[1]
def txt(e, n):
    if e is None: return None
    for c in e:
        if ln(c) == n: return (c.text or '').strip()
def kids(e, n): return [c for c in e if ln(c) == n] if e is not None else []
def kid(e, n):
    k = kids(e, n); return k[0] if k else None

# ---------- читання структури ----------
dims = {}
for d in kids(kid(r, 'Dimensions'), 'Dimension'):
    name = txt(d, 'Name'); attrs = {}; order = []
    for a in kids(kid(d, 'Attributes'), 'Attribute'):
        attrs[txt(a, 'ID')] = dict(name=txt(a, 'Name'), usage=txt(a, 'Usage'),
            rels=[(txt(x, 'AttributeID'), txt(x, 'RelationshipType') or 'Flexible')
                  for x in kids(kid(a, 'AttributeRelationships'), 'AttributeRelationship')])
        order.append(txt(a, 'ID'))
    hier = []
    for h in kids(kid(d, 'Hierarchies'), 'Hierarchy'):
        hier.append((txt(h, 'Name'), [txt(l, 'Name') for l in kids(kid(h, 'Levels'), 'Level')]))
    dims[name] = dict(id=txt(d, 'ID'), attrs=attrs, order=order, hier=hier, type=txt(d, 'Type'))
cube = kid(kid(r, 'Cubes'), 'Cube')
cdims = {txt(c, 'ID'): (txt(c, 'Name'), txt(c, 'DimensionID')) for c in kids(kid(cube, 'Dimensions'), 'Dimension')}
mgs = []
for mg in kids(kid(cube, 'MeasureGroups'), 'MeasureGroup'):
    ms = []
    for m in kids(kid(mg, 'Measures'), 'Measure'):
        ms.append((txt(m, 'Name'), txt(m, 'AggregateFunction') or 'Sum'))
    links = []
    for dd in kids(kid(mg, 'Dimensions'), 'Dimension'):
        keycol = None
        for ca in kids(kid(dd, 'Attributes'), 'Attribute'):
            for kc in kids(kid(ca, 'KeyColumns'), 'KeyColumn'):
                keycol = txt(kid(kc, 'Source'), 'ColumnID')
        links.append((txt(dd, 'CubeDimensionID'), keycol))
    parts = kids(kid(mg, 'Partitions'), 'Partition')
    ads = kids(kid(mg, 'AggregationDesigns'), 'AggregationDesign')
    naggs = len(kids(kid(ads[0], 'Aggregations'), 'Aggregation')) if ads else 0
    mgs.append(dict(id=txt(mg, 'ID'), name=txt(mg, 'Name'), measures=ms, links=links,
                    nparts=len(parts), naggs=naggs, rows=txt(mg, 'EstimatedRows')))
by_id = {m['id']: m for m in mgs}
for m in mgs: print(m['name'], len(m['measures']), 'meas', m['nparts'], 'parts', m['naggs'], 'aggs', m['rows'])
print({k: (len(v['attrs']), v['hier']) for k, v in dims.items()})

def render(name, g, dpi=200):
    open(name + '.dot', 'w', encoding='utf8').write('\n'.join(g))
    subprocess.run(['dot', '-Tpng', name + '.dot', '-o', name + '.png'], check=True)
    subprocess.run(['dot', '-Tsvg', name + '.dot', '-o', name + '.svg'], check=True)
    from PIL import Image
    im = Image.open(name + '.png'); print(name, im.size, round(im.size[0] / 200 * 2.54, 1), 'x', round(im.size[1] / 200 * 2.54, 1), 'cm')

BLUE, GREY = '#1565c0', '#78909c'
MGC = {'NQ Fact Excursions': '#e65100', 'Fact Invoices': '#2e7d32', 'Fact Payments': '#6a1b9a'}
MGC_D = '#ef8a3c'

# ================= CUBE_1: група мір × виміри =================

def hdr(title, color, size=13):
    return f'<TR><TD ALIGN="LEFT" BGCOLOR="{color}"><FONT COLOR="white" POINT-SIZE="{size}"><B>{esc(title)}</B></FONT></TD></TR>'
def mrows(items):
    s = ''
    for nm, ag in items:
        tag = '' if ag == 'Sum' else f'  <FONT COLOR="#b71c1c">({esc(ag)})</FONT>'
        s += f'<TR><TD ALIGN="LEFT" BGCOLOR="#fff8e1">{esc(nm)}{tag}</TD></TR>'
    return s
def info(t):
    return f'<TR><TD ALIGN="LEFT" BGCOLOR="#eceff1"><FONT POINT-SIZE="10">{t}</FONT></TD></TR>'
TB = '<TABLE BORDER="0" CELLBORDER="1" CELLSPACING="0" CELLPADDING="1" BGCOLOR="white">'
sp = lambda n: f'{int(n):,}'.replace(',', ' ')

def dim_node(cid, dname, role=False):
    d = dims[dname]
    s = '<' + TB + hdr(cid, '#42a5f5' if role else BLUE)
    if role:
        s += info('роль виміру Date')
    else:
        extra = f' · ієрархій: {len(d["hier"])}' if d['hier'] else ''
        s += info(f'атрибутів: {len(d["attrs"])}{extra}')
    return s + '</TABLE>>'

def cube1():
    global F
    F_old = F; F = 'fontname="Liberation Sans Narrow"'
    ex, iv, py = by_id['NQ Fact Excursions'], by_id['Fact Invoices'], by_id['Fact Payments']
    cd, bd = by_id['Excursions'], by_id['Excursions 1']
    g = [f'digraph G {{ rankdir=LR; splines=true; nodesep=0.12; ranksep=1.1; dpi=200; newrank=true; graph [{F}, pad=0.25, labelloc=b, labeljust=l,',
         'label=<<TABLE BORDER="0" CELLSPACING="0" CELLPADDING="1"><TR><TD ALIGN="LEFT"><FONT POINT-SIZE="10">Агрегатна функція міри: Sum, якщо не вказано в дужках. Усі групи мір: у режимі MOLAP.<BR ALIGN="LEFT"/>Лінії показують вимірні зв\'язки групи мір; підпис: стовпець ключа дати у таблиці фактів.<BR ALIGN="LEFT"/>Три групи на базі NQ_FactExcursions мають однакові виміри, тому показані одним блоком.<BR ALIGN="LEFT"/></FONT></TD></TR></TABLE>>];',
         f'node [shape=plain, {F}, fontsize=10]; edge [{F}, fontsize=9, penwidth=1.5, arrowsize=0.8];']
    # Excursions + 2 distinct як один блок
    t = '<' + TB + hdr('Measure Group: Excursions', MGC['NQ Fact Excursions'])
    t += info('Джерело: Named Query <B>NQ_FactExcursions</B><BR ALIGN="LEFT"/>(FactExcursions ⋈ DimCustomer)<BR ALIGN="LEFT"/>Партицій: %d за роком (2021–2026)<BR ALIGN="LEFT"/>Агрегацій: %d<BR ALIGN="LEFT"/>≈%s рядків<BR ALIGN="LEFT"/>' % (ex['nparts'], ex['naggs'], sp(ex['rows'])))
    t += mrows(ex['measures'])
    t += hdr('Measure Group: Customers Distinct', MGC_D, 12) + mrows(cd['measures'])
    t += hdr('Measure Group: Buses Distinct', MGC_D, 12) + mrows(bd['measures'])
    t += '</TABLE>>'
    g.append(f'mg_exc [label={t}];')
    for key, nid, src in [('Fact Invoices', 'mg_inv', 'dbo.FactInvoices'), ('Fact Payments', 'mg_pay', 'dbo.FactPayments')]:
        m = by_id[key]
        t = '<' + TB + hdr('Measure Group: ' + m['name'], MGC[key])
        t += info('Джерело: таблиця <B>%s</B><BR ALIGN="LEFT"/>Партицій: %d · агрегацій: %d<BR ALIGN="LEFT"/>≈%s рядків<BR ALIGN="LEFT"/>' % (src, m['nparts'], m['naggs'], sp(m['rows'])))
        t += mrows(m['measures']) + '</TABLE>>'
        g.append(f'{nid} [label={t}];')
    nm = lambda s: 'd_' + s.replace(' ', '_')
    for cid, dn in [('Route', 'Route'), ('Customer', 'Customer'), ('Bus', 'Bus'), ('Driver', 'Driver'), ('Excursion Status', 'Excursion Status'),
                    ('Invoice Status', 'Invoice Status'), ('Payment Method', 'Payment Method')]:
        g.append(f'{nm(cid)} [label={dim_node(cid, dn)}];')
    for role in ['Date', 'Invoice Date', 'Due Date', 'Payment Date']:
        g.append(f'{nm(role)} [label={dim_node(role, "Date", True)}];')
    for dname, key in [('Date', 'DateKey'), ('Route', ''), ('Bus', ''), ('Driver', ''), ('Customer', ''), ('Excursion Status', '')]:
        lab = f', label=" {key} "' if key else ''
        g.append(f'mg_exc -> {nm(dname)} [color="{MGC["NQ Fact Excursions"]}"{lab}];')
    for dname, key in [('Date', 'InvoiceDateKey'), ('Invoice Date', 'InvoiceDateKey'), ('Due Date', 'DueDateKey'), ('Customer', ''), ('Route', ''), ('Invoice Status', '')]:
        lab = f', label=" {key} "' if key else ''
        g.append(f'mg_inv -> {nm(dname)} [color="{MGC["Fact Invoices"]}"{lab}];')
    for dname, key in [('Date', 'PaymentDateKey'), ('Payment Date', 'PaymentDateKey'), ('Invoice Date', 'InvoiceDateKey'), ('Payment Method', ''), ('Customer', ''), ('Route', '')]:
        lab = f', label=" {key} "' if key else ''
        g.append(f'mg_pay -> {nm(dname)} [color="{MGC["Fact Payments"]}"{lab}];')
    g.append('{rank=same; mg_exc; mg_inv; mg_pay;} mg_inv -> mg_pay -> mg_exc [style=invis];')
    g.append('}')
    F = F_old
    return g

# ================= CUBE_2: атрибути, зв'язки атрибутів, ієрархії =================
def cube2(order, small=False):
    g = [f'digraph G {{ rankdir=LR; splines=polyline; nodesep=0.12; ranksep=0.38; dpi=200; newrank=true; graph [{F}, pad=0.25, labelloc=b, labeljust=l,',
         'label=<<TABLE BORDER="0" CELLSPACING="0" CELLPADDING="1"><TR><TD ALIGN="LEFT"><FONT POINT-SIZE="10">Жовтий: ключовий атрибут; стрілка: зв\'язок атрибутів (Attribute Relationship): товста: Rigid, тонка: Flexible.<BR ALIGN="LEFT"/>Жовта нотатка: користувацькі ієрархії виміру.<BR ALIGN="LEFT"/></FONT></TD></TR></TABLE>>];',
         f'node [shape=box, style="rounded,filled", fillcolor="#e3f2fd", color="{BLUE}", {F}, fontsize=10, margin="0.08,0.04"]; edge [{F}, color="#455a64", arrowsize=0.8];']
    ids = {}
    for dn in order:
        d = dims[dn]; pre = 'x_' + dn
        g.append(f'subgraph cluster_{pre} {{ label=<<B>Вимір {esc(dn)}</B>>; labelloc=t; labeljust=l; style="rounded"; color="{BLUE}"; fontsize=13; margin=10;')
        for i, aid in enumerate(d['order']):
            a = d['attrs'][aid]; ids[(dn, aid)] = f'{pre}_{i}'
            fill = ', fillcolor="#fff3b0", color="#f9a825"' if a['usage'] == 'Key' else ''
            g.append(f'  {pre}_{i} [label="{a["name"]}"{fill}];')
        for aid in d['order']:
            for (tid, rt) in d['attrs'][aid]['rels']:
                st = 'penwidth=2.6' if rt == 'Rigid' else 'penwidth=1'
                g.append(f'  {ids[(dn, aid)]} -> {ids[(dn, tid)]} [{st}];')
        hs = '<BR ALIGN="LEFT"/>'.join(f'<B>{esc(hn)}</B>: {esc(" ▸ ".join(lv))}' for hn, lv in d['hier']) + '<BR ALIGN="LEFT"/>'
        g.append(f'  {pre}_h [shape=note, style=filled, fillcolor="#fffde7", color="#f9a825", fontsize=10, label=<{hs}>];')
        key = [aid for aid in d['order'] if d['attrs'][aid]['usage'] == 'Key'][0]
        g.append(f'  {ids[(dn, key)]} -> {pre}_h [style=invis];')
        g.append('}')
    if small:
        g.append('subgraph cluster_small { label=<<B>Прості виміри</B>>; labelloc=t; labeljust=l; style="rounded"; color="#1565c0"; fontsize=13; margin=10;')
        for dn in ['Excursion Status', 'Invoice Status', 'Payment Method']:
            pre = 'y_' + dn.replace(' ', '_')
            g.append(f'  {pre}_k [label="{dn}\\n(ключ + назва)", fillcolor="#fff3b0", color="#f9a825"];')
        g.append('  y_Payment_Method_c [label="Cashless"];  y_Payment_Method_k -> y_Payment_Method_c;')
        g.append('  y_Excursion_Status_k -> y_Invoice_Status_k -> y_Payment_Method_k [style=invis];')
        g.append('}')
    g.append('}')
    return g

if __name__ == '__main__':
    render('CUBE_1_Structure', cube1())
    render('CUBE_2_Dimensions_DateRoute', cube2(['Date', 'Route']))
    render('CUBE_3_Dimensions_Others', cube2(['Customer', 'Bus', 'Driver'], small=True))
