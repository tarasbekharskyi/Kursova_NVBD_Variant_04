/* ============================================================================
   Генерація даних 3/3: рахунки (Invoices) та платежі (Payments)

   Рахунки: по одному на кожну НЕскасовану екскурсію (~94% від екскурсій).
   Платежі (сценарії за випадковим числом 0..99):
        0–54   оплата одним платежем (55%)
       55–74   два платежі: 50% + 50% (20%)
       75–84   три платежі: 30% + 40% + 30% (10%)
       85–89   часткова оплата одним платежем 30–79% (5%)
       90–99   не оплачено (10%)
   Старі рахунки (старші за 180 днів станом на @AsOf) майже завжди оплачені —
   безнадійних боргів лишається лише ~6%, нові рахунки частіше неоплачені.
   Платежі, дата яких пізніша за @AsOf, не створюються (вони «ще не відбулися»).
   Після вставки статус кожного рахунку перераховується за сумою платежів.
   ============================================================================ */
USE ExcursionsDB;
SET NOCOUNT ON;

IF EXISTS (SELECT 1 FROM dbo.Invoices)
BEGIN
    RAISERROR(N'Таблиця Invoices вже містить дані. Скрипт слід запускати на порожніх Invoices/Payments.', 16, 1);
    RETURN;
END;

DECLARE @AsOf DATE = '2026-11-03';   -- «поточна» дата, після якої платежів ще немає

/* ---------- 1. Рахунки ---------- */
INSERT INTO dbo.Invoices (InvoiceNumber, ExcursionID, InvoiceDate, DueDate, Amount, Status)
SELECT  N'INV-' + CAST(YEAR(iv.InvDate) AS NVARCHAR(4)) + N'-'
                + RIGHT(N'0000000' + CAST(e.ExcursionID AS NVARCHAR(10)), 7),
        e.ExcursionID,
        iv.InvDate,
        DATEADD(DAY, 14, iv.InvDate),
        e.TotalPrice,
        N'Unpaid'
FROM dbo.Excursions AS e
CROSS APPLY (SELECT DATEADD(DAY, -(1 + (e.ExcursionID % 14)), CAST(e.StartDateTime AS DATE)) AS InvDate) AS iv
WHERE e.Status <> N'Cancelled'
ORDER BY e.ExcursionID;

PRINT N'Рахунків створено: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

/* ---------- 2. Проміжна таблиця для платежів ---------- */
IF OBJECT_ID('tempdb..#PayStage') IS NOT NULL DROP TABLE #PayStage;

SELECT  i.InvoiceID,
        i.InvoiceDate,
        i.Amount,
        cu.CustomerType,
        CHECKSUM(NEWID()) & 2147483647 AS r1,   -- сценарій
        CHECKSUM(NEWID()) & 2147483647 AS r2,   -- частка часткової оплати
        CHECKSUM(NEWID()) & 2147483647 AS r3,   -- затримка 1-го платежу
        CHECKSUM(NEWID()) & 2147483647 AS r4,   -- затримка 2-го платежу
        CHECKSUM(NEWID()) & 2147483647 AS r5,   -- затримка 3-го платежу
        CHECKSUM(NEWID()) & 2147483647 AS r6    -- спосіб оплати
INTO #PayStage
FROM dbo.Invoices   AS i
JOIN dbo.Excursions AS e  ON e.ExcursionID = i.ExcursionID
JOIN dbo.Customers  AS cu ON cu.CustomerID = e.CustomerID;

/* ---------- 3. Платежі ---------- */
INSERT INTO dbo.Payments (InvoiceID, PaymentDate, Amount, PaymentMethod)
SELECT  s.InvoiceID,
        pd.PayDate,
        pa.Amt,
        pm.Method
FROM #PayStage AS s
CROSS JOIN (VALUES (1), (2), (3)) AS kk(k)
-- сценарій: нові рахунки — як згенеровано; старі — переважно оплачені
CROSS APPLY (SELECT CASE
                      WHEN s.InvoiceDate >= DATEADD(DAY, -180, @AsOf) THEN s.r1 % 100
                      WHEN s.r1 % 100 >= 97 THEN 95
                      WHEN s.r1 % 100 >= 94 THEN 87
                      ELSE (s.r1 % 100) % 85
                    END AS Scn) AS sc
-- кількість платежів у сценарії
CROSS APPLY (SELECT CASE
                      WHEN sc.Scn < 55 THEN 1
                      WHEN sc.Scn < 75 THEN 2
                      WHEN sc.Scn < 85 THEN 3
                      WHEN sc.Scn < 90 THEN 1
                      ELSE 0
                    END AS Cnt) AS c
-- сума k-го платежу
CROSS APPLY (SELECT CASE
                      WHEN sc.Scn < 55 THEN s.Amount
                      WHEN sc.Scn < 75 THEN
                           CASE kk.k WHEN 1 THEN ROUND(s.Amount * 0.5, 2)
                                     ELSE s.Amount - ROUND(s.Amount * 0.5, 2) END
                      WHEN sc.Scn < 85 THEN
                           CASE kk.k WHEN 1 THEN ROUND(s.Amount * 0.3, 2)
                                     WHEN 2 THEN ROUND(s.Amount * 0.4, 2)
                                     ELSE s.Amount - ROUND(s.Amount * 0.3, 2) - ROUND(s.Amount * 0.4, 2) END
                      ELSE ROUND(s.Amount * (0.30 + (s.r2 % 50) / 100.0), 2)
                    END AS Amt) AS pa
-- дата k-го платежу (кожен наступний пізніший за попередній)
CROSS APPLY (SELECT DATEADD(DAY,
                            CASE kk.k
                              WHEN 1 THEN s.r3 % 11
                              WHEN 2 THEN s.r3 % 11 + 3 + s.r4 % 18
                              ELSE        s.r3 % 11 + 3 + s.r4 % 18 + 3 + s.r5 % 18
                            END,
                            s.InvoiceDate) AS PayDate) AS pd
-- спосіб оплати залежить від типу замовника
CROSS APPLY (SELECT CASE
                      WHEN s.CustomerType = 'C' THEN
                           CASE WHEN (s.r6 / 7) % 100 < 85 THEN N'BankTransfer' ELSE N'Card' END
                      ELSE CASE WHEN (s.r6 / 7) % 100 < 45 THEN N'Card'
                                WHEN (s.r6 / 7) % 100 < 70 THEN N'Cash'
                                ELSE N'Online' END
                    END AS Method) AS pm
WHERE kk.k <= c.Cnt
  AND pd.PayDate <= @AsOf
ORDER BY pd.PayDate, s.InvoiceID, kk.k;

PRINT N'Платежів створено: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

/* ---------- 4. Статус рахунку за сумою платежів ---------- */
UPDATE i
SET    i.Status = CASE WHEN ps.Paid >= i.Amount THEN N'Paid'
                       WHEN ps.Paid > 0         THEN N'PartiallyPaid'
                       ELSE N'Unpaid' END
FROM   dbo.Invoices AS i
JOIN  (SELECT InvoiceID, SUM(Amount) AS Paid
       FROM dbo.Payments
       GROUP BY InvoiceID) AS ps
  ON   ps.InvoiceID = i.InvoiceID;

/* ---------- Підсумок ---------- */
SELECT Status, COUNT(*) AS InvoicesCount, SUM(Amount) AS InvoicedAmount
FROM dbo.Invoices
GROUP BY Status
ORDER BY Status;

SELECT COUNT(*) AS PaymentsTotal, SUM(Amount) AS PaymentsAmount FROM dbo.Payments;
