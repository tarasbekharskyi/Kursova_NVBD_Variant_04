# Схема сховища даних ExcursionsDW (сузір'я фактів: 3 таблиці фактів, 8 вимірів)
import subprocess, html
F = 'fontname="DejaVu Sans"'
esc = lambda s: html.escape(str(s))
BLUE, GREY = "#1565c0", "#78909c"
FC = {"FactExcursions": "#e65100", "FactInvoices": "#2e7d32", "FactPayments": "#6a1b9a"}

DIM = {  # ім'я: (колір, заголовок-додаток, [(колонка, тип/роль, прапорець)])
 "DimDate": (BLUE, "", [("DateKey","INT","PK"),("FullDate","DATE","UQ"),("CalendarYear","SMALLINT",""),("CalendarQuarter","TINYINT",""),("CalendarMonth","TINYINT",""),
                        ("MonthName","NVARCHAR",""),("DayOfWeekName","NVARCHAR",""),("IsWeekend","BIT",""),("… ще 9 атрибутів","","")]),
 "DimRoute": (BLUE, "SCD1", [("RouteKey","INT","PK"),("RouteID","INT","BK"),("RouteName","NVARCHAR",""),("CategoryName","NVARCHAR",""),("DestinationCity","NVARCHAR",""),
                        ("DistanceKm","DECIMAL",""),("DistanceBand","NVARCHAR","DC"),("PriceTier","NVARCHAR","DC"),("… ще 7 атрибутів","","")]),
 "DimCustomer": (BLUE, "SCD Type 2", [("CustomerKey","INT","PK"),("CustomerID","INT","BK"),("CustomerName","NVARCHAR",""),("CustomerTypeName","NVARCHAR",""),
                        ("CityName","NVARCHAR","SCD2"),("Region","NVARCHAR","SCD2"),("ValidFrom","DATE",""),("ValidTo","DATE",""),("IsCurrent","BIT",""),("… ще 4 атрибути","","")]),
 "DimBus": (BLUE, "SCD1", [("BusKey","INT","PK"),("BusID","INT","BK"),("PlateNumber","NVARCHAR",""),("BusModel","NVARCHAR",""),("Capacity","SMALLINT",""),
                        ("CapacityClass","NVARCHAR","DC"),("… ще 6 атрибутів","","")]),
 "DimDriver": (BLUE, "SCD1", [("DriverKey","INT","PK"),("DriverID","INT","BK"),("FullName","NVARCHAR",""),("LicenseCategory","NVARCHAR",""),("HireDate","DATE",""),
                        ("ExperienceBand","NVARCHAR","DC"),("IsActive","BIT",""),("… ще 3 атрибути","","")]),
 "DimExcursionStatus": (GREY, "", [("StatusKey","TINYINT","PK"),("StatusCode","NVARCHAR","UQ"),("StatusName","NVARCHAR","")]),
 "DimInvoiceStatus": (GREY, "", [("InvoiceStatusKey","TINYINT","PK"),("StatusCode","NVARCHAR","UQ"),("StatusName","NVARCHAR","")]),
 "DimPaymentMethod": (GREY, "", [("PaymentMethodKey","TINYINT","PK"),("MethodCode","NVARCHAR","UQ"),("MethodName","NVARCHAR",""),("IsCashless","BIT","")]),
}
FACT = {  # ключі + міри
 "FactExcursions": ([("ExcursionID","INT","PK, DD"),("DateKey","INT","FK"),("RouteKey","INT","FK"),("BusKey","INT","FK"),("DriverKey","INT","FK"),("CustomerKey","INT","FK"),("StatusKey","TINYINT","FK")],
                    [("PassengersCount","SMALLINT",""),("SeatsOffered","SMALLINT",""),("TotalPrice","DECIMAL(12,2)",""),("DurationMinutes","INT",""),("DistanceKm","DECIMAL(7,1)",""),("OccupancyPct","DECIMAL(5,2)","DC"),("StartHour","TINYINT",""),("AuditID","BIGINT","")]),
 "FactInvoices": ([("InvoiceID","INT","PK"),("InvoiceNumber","NVARCHAR","DD"),("InvoiceDateKey","INT","FK"),("DueDateKey","INT","FK"),("CustomerKey","INT","FK"),("RouteKey","INT","FK"),("InvoiceStatusKey","TINYINT","FK")],
                  [("Amount","DECIMAL(12,2)",""),("PaidAmount","DECIMAL(12,2)",""),("DebtAmount","DECIMAL(12,2)","DC"),("AuditID","BIGINT","")]),
 "FactPayments": ([("PaymentID","INT","PK"),("InvoiceNumber","NVARCHAR","DD"),("PaymentDateKey","INT","FK"),("InvoiceDateKey","INT","FK"),("CustomerKey","INT","FK"),("RouteKey","INT","FK"),("PaymentMethodKey","TINYINT","FK")],
                  [("Amount","DECIMAL(12,2)",""),("DaysFromInvoice","INT","DC"),("AuditID","BIGINT","")]),
}
def dim_node(n):
    col, tag, rows = DIM[n]
    s = '<<TABLE BORDER="0" CELLBORDER="1" CELLSPACING="0" CELLPADDING="2" BGCOLOR="white">'
    s += f'<TR><TD COLSPAN="2" BGCOLOR="{col}"><FONT COLOR="white" POINT-SIZE="13"><B>{n}</B></FONT>' + (f'<FONT COLOR="#fff3b0" POINT-SIZE="10">  [{tag}]</FONT>' if tag else '') + '</TD></TR>'
    for (c, t, f) in rows:
        bg = "#fff3b0" if f == "PK" else ("#fce4ec" if f == "SCD2" else "white")
        nm = f"<B>{esc(c)}</B>" if f == "PK" else (f"<I>{esc(c)}</I>" if c.startswith("…") else esc(c))
        s += f'<TR><TD ALIGN="LEFT" BGCOLOR="{bg}">{nm}</TD><TD ALIGN="LEFT" BGCOLOR="{bg}">{esc(f)}</TD></TR>'
    return s + '</TABLE>>'
def fact_node(n):
    keys, meas = FACT[n]
    s = '<<TABLE BORDER="0" CELLBORDER="1" CELLSPACING="0" CELLPADDING="2" BGCOLOR="white">'
    s += f'<TR><TD COLSPAN="2" BGCOLOR="{FC[n]}"><FONT COLOR="white" POINT-SIZE="13"><B>{n}</B></FONT></TD></TR>'
    for (c, t, f) in keys:
        bg = "#fff3b0" if "PK" in f else ("#e3f2fd" if f == "FK" else "#f1f8e9")
        nm = f"<B>{esc(c)}</B>" if "PK" in f else esc(c)
        s += f'<TR><TD ALIGN="LEFT" BGCOLOR="{bg}">{nm}</TD><TD ALIGN="LEFT" BGCOLOR="{bg}">{esc(f)}</TD></TR>'
    for (c, t, f) in meas:
        s += f'<TR><TD ALIGN="LEFT" BGCOLOR="#fff8e1">{esc(c)}</TD><TD ALIGN="LEFT" BGCOLOR="#fff8e1">{esc(f)}</TD></TR>'
    return s + '</TABLE>>'


LEGEND = ('<<TABLE BORDER="0" CELLSPACING="0" CELLPADDING="1"><TR><TD ALIGN="LEFT"><FONT POINT-SIZE="10">'
          'PK: сурогатний ключ; BK: бізнес-ключ; UQ: унікальний;<BR ALIGN="LEFT"/>'
          'DD: вироджений вимір; DC: колонка, обчислена в SSIS;<BR ALIGN="LEFT"/>'
          'SCD2: атрибут з історією змін.<BR ALIGN="LEFT"/>'
          'Жовтий: первинний ключ, блакитний: зовнішній ключ, світло-жовтий: міри.<BR ALIGN="LEFT"/>'
          'Показано основні атрибути вимірів; у кожному є рядок «Невідомо» (ключ −1).</FONT></TD></TR></TABLE>>')

def render(name, g):
    open(name + ".dot", "w", encoding="utf8").write("\n".join(g))
    subprocess.run(["dot", "-Tpng", name + ".dot", "-o", name + ".png"], check=True)
    subprocess.run(["dot", "-Tsvg", name + ".dot", "-o", name + ".svg"], check=True)
    from PIL import Image
    im = Image.open(name + ".png"); print(name, im.size, round(im.size[0]/200*2.54,1), "x", round(im.size[1]/200*2.54,1), "cm")

def star(name, fact, top, bottom, edge_labels):
    g = [f'digraph G {{ rankdir=TB; splines=true; nodesep=0.35; ranksep=0.85; dpi=200; graph [{F}, pad=0.2, labelloc=b, labeljust=l, label={LEGEND}];',
         f'node [shape=plain, {F}, fontsize=10]; edge [{F}, fontsize=10, penwidth=1.6, dir=both, arrowsize=0.9, color="{FC[fact]}"];']
    for n in top + bottom: g.append(f'{n} [label={dim_node(n)}];')
    g.append(f'{fact} [label={fact_node(fact)}];')
    g.append("{rank=same; " + " -> ".join(top) + " [style=invis];}")
    if len(bottom) > 1: g.append("{rank=same; " + " -> ".join(bottom) + " [style=invis];}")
    for d in top:
        for lab in edge_labels.get(d, [""]):
            l = f', label=" {lab} "' if lab else ""
            g.append(f'{d} -> {fact} [arrowtail=teetee, arrowhead=crow{l}];')
    for d in bottom:
        g.append(f'{fact} -> {d} [arrowtail=crow, arrowhead=teetee];')
    g.append("}")
    render(name, g)

TOP = ["DimRoute", "DimDate", "DimCustomer"]
star("DW_2_Star_FactExcursions", "FactExcursions", TOP, ["DimBus", "DimDriver", "DimExcursionStatus"], {"DimDate": ["DateKey"]})
star("DW_3_Star_FactInvoices", "FactInvoices", TOP, ["DimInvoiceStatus"], {"DimDate": ["InvoiceDateKey", "DueDateKey"]})
star("DW_4_Star_FactPayments", "FactPayments", TOP, ["DimPaymentMethod"], {"DimDate": ["PaymentDateKey", "InvoiceDateKey"]})

F = 'fontname="Liberation Sans Narrow"'
# ---------- оглядова схема: лише назви ----------
def small(n, color, extra=""):
    ln = {"DimExcursionStatus": "DimExcursion<BR/>Status", "DimInvoiceStatus": "DimInvoice<BR/>Status", "DimPaymentMethod": "DimPayment<BR/>Method"}.get(n, n)
    return f'{n} [label=<<B>{ln}</B>{extra}>, shape=box, style="filled", fillcolor="{color}", fontcolor="white", margin="0.2,0.12", fontsize=14];'
g = [f'digraph G {{ rankdir=TB; splines=true; nodesep=0.35; ranksep=1.1; dpi=200; graph [{F}, pad=0.2, labelloc=b, fontsize=12, labeljust=l, label="Три таблиці фактів (кольорові) спільно використовують виміри.\\lDimDate використовується в кількох ролях (role-playing dimension):\\lдата екскурсії; дата рахунку та строк оплати;\\lдата платежу та дата рахунку.\\l"];',
     f'node [{F}]; edge [{F}, fontsize=10, penwidth=1.6, dir=both, arrowsize=0.8, arrowtail=teetee, arrowhead=crow];']
g += [small("DimRoute", BLUE), small("DimDate", BLUE), small("DimCustomer", BLUE, '<BR/><FONT POINT-SIZE="10">SCD Type 2</FONT>')]
g += [small(f, FC[f]) for f in FC]
g += [small(n, BLUE) for n in ("DimBus", "DimDriver")] + [small(n, GREY) for n in ("DimExcursionStatus", "DimInvoiceStatus", "DimPaymentMethod")]
g.append("{rank=same; DimRoute -> DimDate -> DimCustomer [style=invis];}")
g.append("{rank=same; FactExcursions -> FactInvoices -> FactPayments [style=invis];}")
g.append("{rank=same; DimBus -> DimDriver -> DimExcursionStatus -> DimInvoiceStatus -> DimPaymentMethod [style=invis];}")
for f in FC:
    g.append(f'DimRoute -> {f} [color="{FC[f]}"];'); g.append(f'DimCustomer -> {f} [color="{FC[f]}"];')
g.append(f'DimDate -> FactExcursions [color="{FC["FactExcursions"]}"];')
g.append(f'DimDate -> FactInvoices [color="{FC["FactInvoices"]}"];')
g.append(f'DimDate -> FactPayments [color="{FC["FactPayments"]}"];')
for d in ("DimBus", "DimDriver", "DimExcursionStatus"):
    g.append(f'FactExcursions -> {d} [color="{FC["FactExcursions"]}", arrowtail=crow, arrowhead=teetee];')
g.append(f'FactInvoices -> DimInvoiceStatus [color="{FC["FactInvoices"]}", arrowtail=crow, arrowhead=teetee];')
g.append(f'FactPayments -> DimPaymentMethod [color="{FC["FactPayments"]}", arrowtail=crow, arrowhead=teetee];')
g.append("}")
render("DW_1_Overview", g)
