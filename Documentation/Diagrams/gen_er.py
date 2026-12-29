# Генератор ER-діаграм (концептуальна, логічна, фізична) на основі DDL ExcursionsDB
import subprocess, html

F = 'fontname="Liberation Sans Narrow"'
def esc(s): return html.escape(str(s))

# ---------- таблиці: (ім'я, sql-тип, логічний тип, прапорці, nullable, примітка) ----------
T = {
 "Cities": [("CityID","INT","Integer",["PK"],0),("CityName","NVARCHAR(100)","String",["UQ"],0),("Region","NVARCHAR(100)","String",[],0)],
 "RouteCategories": [("CategoryID","INT","Integer",["PK"],0),("CategoryName","NVARCHAR(100)","String",["UQ"],0),("Description","NVARCHAR(300)","String",[],1)],
 "Routes": [("RouteID","INT","Integer",["PK"],0),("RouteName","NVARCHAR(200)","String",["UQ"],0),("CategoryID","INT","Integer",["FK"],0),
            ("DepartureCityID","INT","Integer",["FK"],0),("DestinationCityID","INT","Integer",["FK"],0),
            ("DistanceKm","DECIMAL(7,1)","Decimal",["CK"],0),("DurationHours","DECIMAL(4,1)","Decimal",["CK"],0),
            ("BasePricePerPerson","DECIMAL(10,2)","Decimal",["CK"],0),("IsActive","BIT","Boolean",["DF"],0)],
 "BusModels": [("BusModelID","INT","Integer",["PK"],0),("Manufacturer","NVARCHAR(50)","String",["UQ"],0),("ModelName","NVARCHAR(80)","String",["UQ"],0),("Capacity","SMALLINT","Integer",["CK"],0)],
 "Buses": [("BusID","INT","Integer",["PK"],0),("PlateNumber","NVARCHAR(12)","String",["UQ"],0),("BusModelID","INT","Integer",["FK"],0),
           ("ManufactureYear","SMALLINT","Integer",["CK"],0),("PurchaseDate","DATE","Date",[],0),("Status","NVARCHAR(20)","String",["CK","DF"],0)],
 "Drivers": [("DriverID","INT","Integer",["PK"],0),("LastName","NVARCHAR(60)","String",[],0),("FirstName","NVARCHAR(50)","String",[],0),("MiddleName","NVARCHAR(60)","String",[],1),
             ("BirthDate","DATE","Date",[],0),("LicenseNumber","NVARCHAR(12)","String",["UQ"],0),("LicenseCategory","NVARCHAR(3)","String",["CK"],0),
             ("HireDate","DATE","Date",["CK"],0),("Phone","NVARCHAR(20)","String",[],1),("IsActive","BIT","Boolean",["DF"],0)],
 "Customers": [("CustomerID","INT","Integer",["PK"],0),("CustomerType","CHAR(1)","Char",["CK"],0),("CustomerName","NVARCHAR(200)","String",[],0),
               ("Phone","NVARCHAR(20)","String",[],1),("Email","NVARCHAR(120)","String",[],1),("CityID","INT","Integer",["FK"],0),("RegisteredDate","DATE","Date",["DF"],0)],
 "Excursions": [("ExcursionID","INT","Integer",["PK"],0),("RouteID","INT","Integer",["FK"],0),("BusID","INT","Integer",["FK"],0),("DriverID","INT","Integer",["FK"],0),
                ("CustomerID","INT","Integer",["FK"],0),("StartDateTime","DATETIME2(0)","DateTime",["CK"],0),("EndDateTime","DATETIME2(0)","DateTime",["CK"],0),
                ("PassengersCount","SMALLINT","Integer",["CK"],0),("TotalPrice","DECIMAL(12,2)","Decimal",["CK"],0),("Status","NVARCHAR(20)","String",["CK","DF"],0)],
 "Invoices": [("InvoiceID","INT","Integer",["PK"],0),("InvoiceNumber","NVARCHAR(20)","String",["UQ"],0),("ExcursionID","INT","Integer",["FK"],0),
              ("InvoiceDate","DATE","Date",[],0),("DueDate","DATE","Date",["CK"],0),("Amount","DECIMAL(12,2)","Decimal",["CK"],0),("Status","NVARCHAR(20)","String",["CK","DF"],0)],
 "Payments": [("PaymentID","INT","Integer",["PK"],0),("InvoiceID","INT","Integer",["FK"],0),("PaymentDate","DATE","Date",[],0),
              ("Amount","DECIMAL(12,2)","Decimal",["CK"],0),("PaymentMethod","NVARCHAR(20)","String",["CK"],0)],
}
FK = [  # (дитина, колонка, батько, колонка PK)
 ("Routes","CategoryID","RouteCategories","CategoryID"),("Routes","DepartureCityID","Cities","CityID"),("Routes","DestinationCityID","Cities","CityID"),
 ("Buses","BusModelID","BusModels","BusModelID"),("Customers","CityID","Cities","CityID"),
 ("Excursions","RouteID","Routes","RouteID"),("Excursions","BusID","Buses","BusID"),("Excursions","DriverID","Drivers","DriverID"),("Excursions","CustomerID","Customers","CustomerID"),
 ("Invoices","ExcursionID","Excursions","ExcursionID"),("Payments","InvoiceID","Invoices","InvoiceID"),
]
IDX = {
 "Excursions": ["IX_Excursions_Start (StartDateTime)","IX_Excursions_Bus_Start (BusID, StartDateTime)","IX_Excursions_Driver_Start (DriverID, StartDateTime)","IX_Excursions_Customer_Start (CustomerID, StartDateTime)","IX_Excursions_Route_Start (RouteID, StartDateTime)"],
 "Invoices": ["IX_Invoices_Excursion (ExcursionID)","IX_Invoices_Date (InvoiceDate)","IX_Invoices_Debt (DueDate) WHERE Status <> Paid"],
 "Payments": ["IX_Payments_Invoice (InvoiceID)","IX_Payments_Date (PaymentDate)"],
 "Customers": ["IX_Customers_City (CityID)","IX_Customers_Name (CustomerName)"],
 "Routes": ["IX_Routes_Category (CategoryID)","IX_Routes_Destination (DestinationCityID)"],
 "Buses": ["IX_Buses_Model (BusModelID)"], "Drivers": ["IX_Drivers_Name (LastName, FirstName)"],
}
HEAD = {"Cities":"#78909c","RouteCategories":"#78909c","BusModels":"#78909c","Routes":"#1565c0","Buses":"#1565c0","Drivers":"#1565c0","Customers":"#1565c0",
        "Excursions":"#e65100","Invoices":"#2e7d32","Payments":"#2e7d32"}
RANKS = [["RouteCategories","Cities","BusModels"],["Routes","Customers","Buses"],["Drivers","Excursions","Invoices"],["Payments"]]
KEYBG = {"PK":"#fff3b0","FK":"#e3f2fd"}

def phys_node(name, mode):
    cols = T[name]
    ncol = 3
    s = f'<<TABLE BORDER="0" CELLBORDER="1" CELLSPACING="0" CELLPADDING="3" BGCOLOR="white">'
    s += f'<TR><TD COLSPAN="{ncol}" BGCOLOR="{HEAD[name]}"><FONT COLOR="white" POINT-SIZE="13"><B>{name}</B></FONT></TD></TR>'
    for (n, st, lt, fl, nul) in cols:
        bg = KEYBG["PK"] if "PK" in fl else (KEYBG["FK"] if "FK" in fl else "white")
        if mode == "logical":
            typ = lt + (" (NULL)" if nul else "")
            flags = ", ".join(x if x != "UQ" else "AK" for x in fl if x in ("PK","FK","UQ"))
        else:
            typ = st + (" NULL" if nul else "")
            flags = ", ".join(fl)
        nm = f"<B>{esc(n)}</B>" if "PK" in fl else esc(n)
        s += (f'<TR><TD ALIGN="LEFT" PORT="{n}" BGCOLOR="{bg}">{nm}</TD><TD ALIGN="LEFT" BGCOLOR="{bg}">{esc(typ)}</TD>'
              f'<TD ALIGN="LEFT" BGCOLOR="{bg}">{esc(flags)}</TD></TR>')
    if False and mode == "physical" and name in IDX:
        s += f'<TR><TD COLSPAN="{ncol}" ALIGN="LEFT" BGCOLOR="#f5f5f5"><FONT POINT-SIZE="8.5"><I>Індекси:</I><BR ALIGN="LEFT"/>'
        s += "".join(esc(i) + '<BR ALIGN="LEFT"/>' for i in IDX[name]) + '</FONT></TD></TR>'
    s += '</TABLE>>'
    return s

def build(mode):
    g = [f'digraph G {{ rankdir=TB; splines=true; nodesep=0.3; ranksep=0.6; dpi=200; graph [{F}, pad=0.15]; ',
         f'node [shape=plain, {F}, fontsize=10]; edge [{F}, fontsize=9, color="#455a64", penwidth=1.2, dir=both, arrowtail=teetee, arrowhead=crowodot, arrowsize=0.9];']
    for r in RANKS:
        for n in r: g.append(f'{n} [label={phys_node(n, mode)}];')
        if len(r) > 1: g.append("{rank=same; " + " -> ".join(r) + " [style=invis];}")
    for (c, cc, p, pc) in FK:
        lab = ""
        if c == "Routes" and cc == "DepartureCityID": lab = ' [label=" відправлення "]'
        if c == "Routes" and cc == "DestinationCityID": lab = ' [label=" призначення "]'
        g.append(f'{p} -> {c}{lab};')
    g.append("}")
    return "\n".join(g)

# ---------- концептуальна модель ----------
CONC = {
 "Місто": ["назва", "область"],
 "Категорія маршруту": ["назва", "опис"],
 "Маршрут": ["назва", "відстань", "тривалість", "базова ціна за особу", "ознака чинності"],
 "Модель автобуса": ["виробник", "назва моделі", "місткість"],
 "Автобус": ["державний номер", "рік випуску", "дата купівлі", "стан"],
 "Шофер": ["ПІБ", "дата народження", "номер посвідчення", "категорія", "дата прийому", "телефон", "ознака чинності"],
 "Замовник": ["тип (особа / організація)", "назва або ПІБ", "телефон", "email", "дата реєстрації"],
 "Екскурсія": ["початок", "завершення", "кількість пасажирів", "вартість", "статус"],
 "Рахунок": ["номер", "дата виставлення", "строк оплати", "сума", "статус"],
 "Платіж": ["дата", "сума", "спосіб оплати"],
}
CCOL = {"Місто":"#78909c","Категорія маршруту":"#78909c","Модель автобуса":"#78909c","Маршрут":"#1565c0","Автобус":"#1565c0","Шофер":"#1565c0","Замовник":"#1565c0","Екскурсія":"#e65100","Рахунок":"#2e7d32","Платіж":"#2e7d32"}
CREL = [ # (дитина, батько, підпис)
 ("Маршрут","Місто","починається в"),("Маршрут","Місто","закінчується в"),("Замовник","Місто","проживає в"),
 ("Маршрут","Категорія маршруту","належить до"),("Автобус","Модель автобуса","має модель"),
 ("Екскурсія","Маршрут","проходить за"),("Екскурсія","Автобус","виконується на"),("Екскурсія","Шофер","веде"),("Екскурсія","Замовник","замовляє"),
 ("Рахунок","Екскурсія","виставляється за"),("Платіж","Рахунок","погашає"),
]
CR = [["Категорія маршруту","Місто","Модель автобуса"],["Маршрут","Замовник","Автобус"],["Шофер","Екскурсія","Рахунок"],["Платіж"]]
def conc_node(n):
    s = f'<<TABLE BORDER="0" CELLBORDER="1" CELLSPACING="0" CELLPADDING="4" BGCOLOR="white"><TR><TD BGCOLOR="{CCOL[n]}"><FONT COLOR="white" POINT-SIZE="13"><B>{esc(n)}</B></FONT></TD></TR>'
    s += '<TR><TD ALIGN="LEFT"><FONT POINT-SIZE="10">' + "".join(f"• {esc(a)}<BR ALIGN=\"LEFT\"/>" for a in CONC[n]) + '</FONT></TD></TR></TABLE>>'
    return s
def build_conc():
    g = [f'digraph G {{ rankdir=TB; splines=true; nodesep=0.5; ranksep=0.8; dpi=200; graph [{F}, pad=0.15];',
         f'node [shape=plain, {F}, fontsize=10]; edge [{F}, fontsize=10, color="#455a64", penwidth=1.3, dir=both, arrowtail=teetee, arrowhead=crowodot, arrowsize=1.0];']
    for r in CR:
        for n in r: g.append(f'"{n}" [label={conc_node(n)}];')
        if len(r) > 1: g.append("{rank=same; " + " -> ".join(f'"{n}"' for n in r) + " [style=invis];}")
    for (c, p, lab) in CREL: g.append(f'"{p}" -> "{c}" [label=" {lab} "];')
    g.append("}")
    return "\n".join(g)

def render(name, dot):
    open(name + ".dot", "w", encoding="utf8").write(dot)
    subprocess.run(["dot", "-Tpng", name + ".dot", "-o", name + ".png"], check=True)
    subprocess.run(["dot", "-Tsvg", name + ".dot", "-o", name + ".svg"], check=True)

render("ER_1_Conceptual", build_conc())
render("ER_2_Logical", build("logical"))
render("ER_3_Physical", build("physical"))
from PIL import Image
for n in ("ER_1_Conceptual","ER_2_Logical","ER_3_Physical"):
    im = Image.open(n + ".png"); print(n, im.size, round(im.size[0]/200*2.54,1), "x", round(im.size[1]/200*2.54,1), "cm")
