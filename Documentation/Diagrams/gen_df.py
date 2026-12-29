# -*- coding: utf-8 -*-
"""Схеми SSIS (Control Flow / Data Flow) за фактичними пакетами 00_Master_ETL, 01_Load_Dimensions, 02_Load_Facts."""
import subprocess
from html import escape as esc
from PIL import Image

F = 'fontname="DejaVu Sans"'
KIND = {  # fill, border, підпис типу компонента
    "src": ("#E8F5E9", "#2E7D32", "OLE DB Source"),
    "der": ("#E3F2FD", "#1565C0", "Derived Column"),
    "csp": ("#E3F2FD", "#1565C0", "Conditional Split"),
    "srt": ("#E3F2FD", "#1565C0", "Sort"),
    "agg": ("#E3F2FD", "#1565C0", "Aggregate"),
    "dcv": ("#E3F2FD", "#1565C0", "Data Conversion"),
    "una": ("#E3F2FD", "#1565C0", "Union All"),
    "lkp": ("#F3E5F5", "#6A1B9A", "Lookup"),
    "cmd": ("#FFF8E1", "#F9A825", "OLE DB Command"),
    "dst": ("#FFF3E0", "#E65100", "OLE DB Destination"),
    "sql": ("#ECEFF1", "#455A64", "Execute SQL Task"),
    "dft": ("#E1F5FE", "#0277BD", "Data Flow Task"),
    "ept": ("#E1F5FE", "#0277BD", "Execute Package Task"),
    "scr": ("#FFFDE7", "#827717", "Script Task"),
    "fel": ("#ECEFF1", "#455A64", "Foreach Loop"),
}
ERR = "#C62828"

LEG_DF = ("Зелений: джерело; синій: перетворення; фіолетовий: Lookup; жовтий: OLE DB Command;\n"
          "помаранчевий: приймач; червоний пунктир: потік помилкових рядків")
LEG_CF = ("Блакитний: Data Flow / Execute Package; сірий: Execute SQL Task; жовтий: Script Task;\n"
          "усі стрілки: обмеження передування «Success»")


def node(nid, title, kind, lines=(), width=None):
    fill, border, tname = KIND[kind]
    rows = [f'<TR><TD ALIGN="CENTER"><B>{esc(title)}</B></TD></TR>',
            f'<TR><TD ALIGN="CENTER"><FONT POINT-SIZE="8" COLOR="#546E7A">{esc(tname)}</FONT></TD></TR>']
    for ln in lines:
        rows.append(f'<TR><TD ALIGN="LEFT"><FONT POINT-SIZE="8.5">{esc(ln)}</FONT></TD></TR>')
    w = f' FIXEDSIZE="FALSE" WIDTH="{width}"' if width else ""
    html = (f'<<TABLE BORDER="0" CELLBORDER="0" CELLSPACING="0" CELLPADDING="1"{w}>' + "".join(rows) + "</TABLE>>")
    pw = "2.2" if kind in ("dft", "ept") else "1.4"
    return (f'{nid} [label={html}, shape=box, style="rounded,filled", fillcolor="{fill}", color="{border}", '
            f'penwidth={pw}, margin="0.14,0.07"];')


def edge(a, b, label="", err=False, extra=""):
    attrs = []
    if label:
        attrs.append(f'label=<<FONT POINT-SIZE="8.5">{esc(label)}</FONT>>')
    if err:
        attrs.append(f'color="{ERR}", fontcolor="{ERR}", style=dashed')
    if extra:
        attrs.append(extra)
    return f'{a} -> {b} [{", ".join(attrs)}];'


def legend(text):
    body = "".join(esc(x) + '<BR ALIGN="LEFT"/>' for x in text.split("\n"))
    return (f'<<TABLE BORDER="0" CELLPADDING="1"><TR><TD ALIGN="LEFT"><FONT POINT-SIZE="9">{body}</FONT></TD></TR></TABLE>>')


def cluster(cid, title, body, style="dashed", color="#78909C", fill="#FAFAFA", just="l"):
    return (f'subgraph cluster_{cid} {{ label=<<B>{esc(title)}</B>>; labeljust={just}; labelloc=t; fontsize=10; style="{style},rounded,filled"; '
            f'color="{color}"; fillcolor="{fill}"; margin=12;\n' + "\n".join(body) + "\n}")


def PAD(n):
    return f'{n} [shape=box, style=invis, label="", width=3.0, height=0.05];'


def render(name, body, leg, rankdir="TB", nodesep=0.35, ranksep=0.45, splines="ortho"):
    g = [f'digraph G {{ rankdir={rankdir}; splines={splines}; nodesep={nodesep}; ranksep={ranksep}; dpi=200; compound=true; newrank=true; '
         f'graph [{F}, pad=0.2, labelloc=b, labeljust=l, fontsize=9, label={legend(leg)}]; '
         f'node [{F}, fontsize=10]; edge [{F}, fontsize=9, color="#455A64", arrowsize=0.8, penwidth=1.3];']
    g += body
    g.append("}")
    open(name + ".dot", "w", encoding="utf8").write("\n".join(g))
    subprocess.run(["dot", "-Tpng", name + ".dot", "-o", name + ".png"], check=True, stderr=subprocess.DEVNULL)
    subprocess.run(["dot", "-Tsvg", name + ".dot", "-o", name + ".svg"], check=True, stderr=subprocess.DEVNULL)
    im = Image.open(name + ".png")
    print(name, im.size, round(im.size[0] / 200 * 2.54, 1), "x", round(im.size[1] / 200 * 2.54, 1), "cm")


# =====================================================================================
# DF-1  Control Flow головного пакета 00_Master_ETL
# =====================================================================================
b = []
b.append(node("start", "SQL Audit Start", "sql", ["EXEC etl.usp_AuditStart", "→ змінна User::AuditID"]))
b.append(node("ept1", "EPT Dimensions", "ept", ["запускає 01_Load_Dimensions.dtsx", "(контейнер SEQ Load Dimensions)"]))
b.append(node("ept2", "EPT Facts", "ept", ["запускає 02_Load_Facts.dtsx", "(контейнер SEQ Load Facts)"]))
b.append(node("ql1", "SQL Load CheckList", "sql", ["SELECT з etl.DqCheckList", "→ User::CheckList"]))
b.append(node("cnt", "SQL Count Rows", "sql", ["для кожного рядка CheckList:", "INSERT INTO etl.DqRowCounts", "(рядки джерела та DW)"]))
fel_txt = cluster("fel", "FEL Check Tables (ADO)", ["cnt;", PAD("padf")], style="solid", color="#455A64", fill="#F5F5F5", just="r")
b.append(node("ql3", "SQL Clear DQ Issues", "sql", ["DELETE з etl.ErrorRows", "(Missing email, Bus not active)"]))
b.append(node("ql4", "DFT Collect DQ Issues", "dft", ["Customers без e-mail та", "неактивні автобуси → etl.ErrorRows"]))
b.append(cluster("seqq", "SEQ Quality Checks", ["ql1;", PAD("padq"), fel_txt, "ql3;", "ql4;"], just="r"))
b.append("{rank=same; ql1; padq;}"); b.append("ql1 -> padq [style=invis];")
b.append("{rank=same; cnt; padf;}"); b.append("cnt -> padf [style=invis];")
b.append(node("scr", "SCR Build Summary", "scr", ["C#: формує рядок підсумку", "→ User::RunSummary"]))
b.append(node("end", "SQL Audit End", "sql", ["EXEC etl.usp_AuditEnd", "(Success, кількість рядків фактів)"]))
b.append(node("onerr", "SQL Log Error", "sql", ["Обробник події OnError:", "usp_AuditEnd (Failed, текст помилки)"]))
for a, c in [("start", "ept1"), ("ept1", "ept2"), ("ept2", "ql1"), ("ql1", "cnt"), ("cnt", "ql3"), ("ql3", "ql4"), ("ql4", "scr"), ("scr", "end")]:
    b.append(edge(a, c, extra='ltail=cluster_seqd' if False else ""))
b.append(f'end -> onerr [style=invis];')
b.append(f'onerr [color="{ERR}", penwidth=1.6, style="rounded,filled,dashed"];')
b.append("{rank=same; end; onerr;}")
render("DF_1_Master_ControlFlow", b, LEG_CF, ranksep=0.28, splines="polyline")

# =====================================================================================
# DF-2  Control Flow пакетів 01_Load_Dimensions і 02_Load_Facts (поруч)
# =====================================================================================
b = []
d = [("dR", "DFT Load DimRoute", "dft", ["SCD 1; валідація маршрутів"]),
     ("dB", "DFT Load DimBus", "dft", ["SCD 1"]),
     ("dD", "DFT Load DimDriver", "dft", ["SCD 1"]),
     ("dT", "SQL Truncate Staging", "sql", ["TRUNCATE etl.StgCustomerChanged"]),
     ("dC", "DFT Load DimCustomer", "dft", ["нові версії та зміни SCD 2 → staging"]),
     ("dS", "SQL Apply SCD2 Customer", "sql", ["транзакція: закрити стару версію,", "додати нову, очистити staging"])]
for i, t, k, l in d:
    b.append(node(i, t, k, l))
b.append(cluster("p01", "Пакет 01_Load_Dimensions", [x[0] + ";" for x in d]))
for a, c in zip(d, d[1:]):
    b.append(edge(a[0], c[0]))
f = [("fG1", "SQL Get Watermark Excursions", "sql", ["LastLoadedID → User::LastExcursionID"]),
     ("fE", "DFT Load FactExcursions", "dft", ["інкрементальне завантаження"]),
     ("fS1", "SQL Set Watermark Excursions", "sql", ["etl.usp_SetWatermark (MAX ExcursionID)"]),
     ("fG2", "SQL Get Watermark Payments", "sql", ["LastLoadedID → User::LastPaymentID"]),
     ("fP", "DFT Load FactPayments", "dft", ["інкрементальне завантаження"]),
     ("fS2", "SQL Set Watermark Payments", "sql", ["etl.usp_SetWatermark (MAX PaymentID)"]),
     ("fT", "SQL Truncate Invoice Staging", "sql", ["TRUNCATE etl.StgInvoicePaid,", "TRUNCATE dbo.FactInvoices"]),
     ("fA", "DFT Aggregate InvoicePaid", "dft", ["сума платежів за рахунками"]),
     ("fI", "DFT Load FactInvoices", "dft", ["повне перезавантаження"])]
for i, t, k, l in f:
    b.append(node(i, t, k, l))
b.append(cluster("p02", "Пакет 02_Load_Facts", [x[0] + ";" for x in f]))
for a, c in zip(f, f[1:]):
    b.append(edge(a[0], c[0]))
b.append("{rank=same; dR; fG1;}")
render("DF_2_Packages01_02_ControlFlow", b, LEG_CF, nodesep=0.5, ranksep=0.32, splines="polyline")

# =====================================================================================
# DF-3  Data Flow: DFT Load DimRoute
# =====================================================================================
b = []
b.append(node("s", "SRC Routes", "src", ["dbo.Routes (ExcursionsDB)"]))
b.append(node("l1", "LKP Category", "lkp", ["RouteCategories → CategoryName"]))
b.append(node("l2", "LKP Destination", "lkp", ["Cities → місто, область призначення"]))
b.append(node("l3", "LKP Departure", "lkp", ["Cities → місто відправлення"]))
b.append(node("d1", "DER Bands", "der", ["DistanceBand, DurationBand, PriceTier"]))
b.append(node("c1", "CSP Validate", "csp", ["Invalid: відстань, тривалість або ціна ≤ 0,", "або порожня назва"]))
b.append(node("l4", "LKP ExistingRoute", "lkp", ["DimRoute за RouteID (SCD 1)"]))
b.append(node("m1", "CMD Update DimRoute", "cmd", ["UPDATE dbo.DimRoute ... WHERE RouteID = ?"]))
b.append(node("i1", "DST DimRoute Insert", "dst", ["dbo.DimRoute (fast load)"]))
b.append(node("d2", "DER ErrorInfo", "der", ["SourceTable, BusinessKey,", "ErrorType, ErrorDescription"]))
b.append(node("e1", "DST ErrorRows", "dst", ["etl.ErrorRows"]))
for a, c, lab in [("s", "l1", ""), ("l1", "l2", "Match"), ("l2", "l3", "Match"), ("l3", "d1", "Match"), ("d1", "c1", ""),
                  ("c1", "l4", "Valid"), ("l4", "m1", "Match"), ("l4", "i1", "No Match")]:
    b.append(edge(a, c, lab))
b.append(edge("c1", "d2", "Invalid", err=True))
b.append(edge("d2", "e1", err=True))
b.append("{rank=same; m1; i1;}")
b.append("{rank=same; d2; l4;}")
render("DF_3_Data_DimRoute", b, LEG_DF, nodesep=0.5)

# =====================================================================================
# DF-4  Data Flow: DimBus і DimDriver
# =====================================================================================
b = []
bus = [("bs", "SRC Buses", "src", ["Buses JOIN BusModels"]),
       ("bd", "DER BusAttrs", "der", ["BusModel = виробник + модель", "CapacityClass за місткістю"]),
       ("bl", "LKP ExistingBus", "lkp", ["DimBus за BusID"]),
       ("bm", "CMD Update DimBus", "cmd", ["UPDATE dbo.DimBus ... WHERE BusID = ?"]),
       ("bi", "DST DimBus Insert", "dst", ["dbo.DimBus"])]
drv = [("ds", "SRC Drivers", "src", ["dbo.Drivers"]),
       ("dd", "DER DriverAttrs", "der", ["FullName, HireYear,", "ExperienceBand за стажем"]),
       ("dl", "LKP ExistingDriver", "lkp", ["DimDriver за DriverID"]),
       ("dm", "CMD Update DimDriver", "cmd", ["UPDATE dbo.DimDriver ... WHERE DriverID = ?"]),
       ("di", "DST DimDriver Insert", "dst", ["dbo.DimDriver"])]
for grp in (bus, drv):
    for i, t, k, l in grp:
        b.append(node(i, t, k, l))
b.append(cluster("cb", "DFT Load DimBus", [x[0] + ";" for x in bus]))
b.append(cluster("cd", "DFT Load DimDriver", [x[0] + ";" for x in drv]))
for p in ("b", "d"):
    s, dd, l, m, i = p + "s", p + "d", p + "l", p + "m", p + "i"
    b.append(edge(s, dd)); b.append(edge(dd, l))
    b.append(edge(l, m, "Match")); b.append(edge(l, i, "No Match"))
    b.append(f"{{rank=same; {m}; {i};}}")
render("DF_4_Data_DimBus_DimDriver", b, LEG_DF, nodesep=0.35, splines="polyline")

# DF-4a: той самий потік лише для DimBus (для пояснювальної записки; DimDriver побудовано аналогічно)
b2 = []
for i_, t_, k_, l_ in bus:
    b2.append(node(i_, t_, k_, l_))
b2.append(cluster("cb", "DFT Load DimBus", [x[0] + ";" for x in bus]))
b2.append(edge("bs", "bd")); b2.append(edge("bd", "bl"))
b2.append(edge("bl", "bm", "Match")); b2.append(edge("bl", "bi", "No Match"))
b2.append("{rank=same; bm; bi;}")
render("DF_4a_Data_DimBus", b2, LEG_DF, nodesep=0.35, splines="polyline")

# =====================================================================================
# DF-5  Data Flow: DimCustomer (SCD Type 2)
# =====================================================================================
b = []
b.append(node("s", "SRC Customers", "src", ["Customers JOIN Cities"]))
b.append(node("so", "SRT Dedup", "srt", ["сортування за CustomerID", "з видаленням дублікатів"]))
b.append(node("d", "DER CustomerAttrs", "der", ["CustomerTypeName, RegistrationYear,", "ValidFrom = RegisteredDate"]))
b.append(node("l", "LKP CurrentCustomer", "lkp", ["поточна версія (IsCurrent = 1)", "→ CustomerKey, OldCityName, OldRegion"]))
b.append(node("i", "DST DimCustomer Insert", "dst", ["dbo.DimCustomer", "новий замовник: перша версія"]))
b.append(node("c", "CSP Changed", "csp", ["Changed: CityName ≠ OldCityName", "або Region ≠ OldRegion"]))
b.append(node("g", "DST StgCustomerChanged", "dst", ["etl.StgCustomerChanged", "(з OldCustomerKey)"]))
b.append(node("n", "Не змінені", "csp", ["вихід за замовчуванням", "не підключено, рядки відкидаються"]).replace("Conditional Split", "Default Output"))
b.append(node("a", "SQL Apply SCD2 Customer", "sql", ["наступна задача Control Flow:", "UPDATE: закрити стару версію", "(ValidTo = вчора, IsCurrent = 0);", "INSERT: нова версія", "(ValidFrom = сьогодні, ValidTo = 9999-12-31)"]))
b.append('n [style="rounded,dashed,filled", color="#90A4AE", fillcolor="#FAFAFA"];')
b.append('a [style="rounded,dashed,filled"];')
for a_, c_, lab in [("s", "so", ""), ("so", "d", ""), ("d", "l", ""), ("l", "i", "No Match"), ("l", "c", "Match"), ("c", "g", "Changed")]:
    b.append(edge(a_, c_, lab))
b.append(edge("c", "n", "Default"))
b.append(edge("g", "a", "після завершення DFT"))
b.append("{rank=same; i; c;}")
render("DF_5_Data_DimCustomer_SCD2", b, LEG_DF, nodesep=0.55)

# =====================================================================================
# DF-6  Data Flow: FactExcursions
# =====================================================================================
b = []
b.append(node("s", "SRC Excursions", "src", ["Excursions + Buses + BusModels + Routes", "LEFT JOIN DimCustomer за датою екскурсії", "(діапазон ValidFrom–ValidTo, SCD 2)", "WHERE ExcursionID > ?  (водяний знак)"]))
b.append(node("d1", "DER FactAttrs", "der", ["DateKey = YYYYMMDD", "StartHour, DurationMinutes", "OccupancyPct = пасажири × 100 / місця"]))
b.append(node("l1", "LKP Route", "lkp", ["DimRoute за RouteID"]))
b.append(node("l2", "LKP Bus", "lkp", ["DimBus за BusID"]))
b.append(node("l3", "LKP Driver", "lkp", ["DimDriver за DriverID"]))
b.append(node("l4", "LKP Status", "lkp", ["DimExcursionStatus за StatusCode"]))
b.append(node("d2", "DER Defaults", "der", ["Lookup: Ignore failure → при відсутності", "збігу ключ = NULL; тут NULL → −1 (Невідомо)", "StatusKey: NULL → 0"]))
b.append(node("t", "DST FactExcursions", "dst", ["dbo.FactExcursions (fast load)"]))
for a_, c_, lab in [("s", "d1", ""), ("d1", "l1", ""), ("l1", "l2", "Match"), ("l2", "l3", "Match"), ("l3", "l4", "Match"), ("l4", "d2", "Match"), ("d2", "t", "")]:
    b.append(edge(a_, c_, lab))
render("DF_6_Data_FactExcursions", b, LEG_DF, ranksep=0.4)

# =====================================================================================
# DF-7  Data Flow: StgInvoicePaid, FactInvoices, FactPayments
# =====================================================================================
b = []
F_old = F; F = 'fontname="Liberation Sans Narrow"'
b.append(node("ps", "SRC Payments", "src", ["Payments + Invoices + Excursions;", "LEFT JOIN DimCustomer (SCD 2),", "DimRoute, DimPaymentMethod", "WHERE PaymentID > ?  (водяний знак)"]))
b.append(node("pd", "DER PayAttrs", "der", ["PaymentDateKey, InvoiceDateKey", "DaysFromInvoice =", "дата платежу − дата рахунку"]))
b.append(node("pt", "DST FactPayments", "dst", ["dbo.FactPayments"]))
b.append(cluster("cp", "DFT Load FactPayments", ["ps;", "pd;", "pt;"]))
b.append(node("as", "SRC PaymentsForAgg", "src", ["InvoiceID, Amount", "з dbo.Payments"]))
b.append(node("aa", "AGG SumPayments", "agg", ["GROUP BY InvoiceID", "SUM(Amount) → PaidAmount", "COUNT(*) → PaymentsCount"]))
b.append(node("at", "DST InvoicePaid", "dst", ["etl.StgInvoicePaid"]))
b.append(cluster("ca", "DFT Aggregate InvoicePaid", ["as;", "aa;", "at;"]))
b.append(node("is", "SRC Invoices", "src", ["Invoices + Excursions;", "LEFT JOIN DimCustomer (SCD 2),", "DimRoute, DimInvoiceStatus,", "etl.StgInvoicePaid → PaidAmount"]))
b.append(node("id", "DER InvoiceAttrs", "der", ["InvoiceDateKey, DueDateKey", "DebtAmount = Amount − PaidAmount"]))
b.append(node("it", "DST FactInvoices", "dst", ["dbo.FactInvoices"]))
b.append(cluster("ci", "DFT Load FactInvoices", ["is;", "id;", "it;"]))
for a_, c_ in [("as", "aa"), ("aa", "at"), ("is", "id"), ("id", "it"), ("ps", "pd"), ("pd", "pt")]:
    b.append(edge(a_, c_))
b.append("{rank=same; ps; as; is;}")
b.append("ps -> as -> is [style=invis];")
render("DF_7_Data_Invoices_Payments", b, LEG_DF, nodesep=0.4, ranksep=0.4, splines="polyline")
F = F_old

# =====================================================================================
# DF-8  Data Flow: DFT Collect DQ Issues (головний пакет)
# =====================================================================================
b = []
b.append(node("s1", "SRC CustomersDQ", "src", ["Customers WHERE Email IS NULL", "ErrorType = Missing email"]))
b.append(node("s2", "SRC BusesDQ", "src", ["Buses WHERE Status <> 'Active'", "ErrorType = Bus not active"]))
b.append(node("v1", "DCV Customers", "dcv", ["EntityID (int) →", "BusinessKey (nvarchar 100)"]))
b.append(node("v2", "DCV Buses", "dcv", ["EntityID (int) →", "BusinessKey (nvarchar 100)"]))
b.append(node("u", "UNA Issues", "una", ["об'єднання двох потоків", "без сортування"]))
b.append(node("t", "DST DQ Issues", "dst", ["etl.ErrorRows"]))
for a_, c_ in [("s1", "v1"), ("s2", "v2"), ("v1", "u"), ("v2", "u"), ("u", "t")]:
    b.append(edge(a_, c_))
b.append("{rank=same; s1; s2;}")
render("DF_8_Data_CollectDQIssues", b, LEG_DF, nodesep=0.6)
