/* ============================================================================
   Верифікація даних (етап 2.4 методички)
   Результати (таблиці та скріншоти) йдуть у розділ 2 пояснювальної записки.
   ============================================================================ */
USE ExcursionsDB;
SET NOCOUNT ON;

/* ---------- 1. Кількість записів ---------- */
SELECT N'Cities'          AS TableName, COUNT(*) AS RowsCount FROM dbo.Cities
UNION ALL SELECT N'RouteCategories', COUNT(*) FROM dbo.RouteCategories
UNION ALL SELECT N'Routes',          COUNT(*) FROM dbo.Routes
UNION ALL SELECT N'BusModels',       COUNT(*) FROM dbo.BusModels
UNION ALL SELECT N'Buses',           COUNT(*) FROM dbo.Buses
UNION ALL SELECT N'Drivers',         COUNT(*) FROM dbo.Drivers
UNION ALL SELECT N'Customers',       COUNT(*) FROM dbo.Customers
UNION ALL SELECT N'Excursions',      COUNT(*) FROM dbo.Excursions
UNION ALL SELECT N'Invoices',        COUNT(*) FROM dbo.Invoices
UNION ALL SELECT N'Payments',        COUNT(*) FROM dbo.Payments;

/* ---------- 2. Перевірка вимог методички ---------- */
SELECT N'Екскурсій >= 10 000'               AS Requirement, COUNT(*) AS Actual,
       CASE WHEN COUNT(*) >= 10000  THEN N'OK' ELSE N'FAIL' END AS Result FROM dbo.Excursions
UNION ALL
SELECT N'Автобусів >= 500',                 COUNT(*), CASE WHEN COUNT(*) >= 500    THEN N'OK' ELSE N'FAIL' END FROM dbo.Buses
UNION ALL
SELECT N'Записів у фактах (екскурсії) >= 500 000', COUNT(*), CASE WHEN COUNT(*) >= 500000 THEN N'OK' ELSE N'FAIL' END FROM dbo.Excursions
UNION ALL
SELECT N'Записів у довіднику замовників >= 100 000', COUNT(*), CASE WHEN COUNT(*) >= 100000 THEN N'OK' ELSE N'FAIL' END FROM dbo.Customers
UNION ALL
SELECT N'Історія >= 5 років (днів)', DATEDIFF(DAY, MIN(StartDateTime), MAX(StartDateTime)) + 1,
       CASE WHEN DATEDIFF(DAY, MIN(StartDateTime), MAX(StartDateTime)) + 1 >= 1825 THEN N'OK' ELSE N'FAIL' END FROM dbo.Excursions;

/* ---------- 3. Перевірка цілісності й бізнес-логіки (усі результати мають бути 0) ---------- */
-- 3.1 Перетини автобусів у часі
SELECT N'Перетини автобусів' AS CheckName, COUNT(*) AS Violations
FROM (SELECT StartDateTime,
             MAX(EndDateTime) OVER (PARTITION BY BusID ORDER BY StartDateTime
                                    ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS PrevMaxEnd
      FROM dbo.Excursions WHERE Status <> N'Cancelled') AS t
WHERE PrevMaxEnd > StartDateTime;

-- 3.2 Перетини шоферів у часі
SELECT N'Перетини шоферів' AS CheckName, COUNT(*) AS Violations
FROM (SELECT StartDateTime,
             MAX(EndDateTime) OVER (PARTITION BY DriverID ORDER BY StartDateTime
                                    ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS PrevMaxEnd
      FROM dbo.Excursions WHERE Status <> N'Cancelled') AS t
WHERE PrevMaxEnd > StartDateTime;

-- 3.3 Пасажирів більше за місткість
SELECT N'Пасажирів > місткості' AS CheckName, COUNT(*) AS Violations
FROM dbo.Excursions AS e
JOIN dbo.Buses      AS b ON b.BusID = e.BusID
JOIN dbo.BusModels  AS m ON m.BusModelID = b.BusModelID
WHERE e.PassengersCount > m.Capacity;

-- 3.4 Екскурсія раніше купівлі автобуса / найму шофера
SELECT N'Екскурсія раніше купівлі/найму' AS CheckName, COUNT(*) AS Violations
FROM dbo.Excursions AS e
JOIN dbo.Buses   AS b ON b.BusID = e.BusID
JOIN dbo.Drivers AS d ON d.DriverID = e.DriverID
WHERE CAST(e.StartDateTime AS DATE) < b.PurchaseDate
   OR CAST(e.StartDateTime AS DATE) < d.HireDate;

-- 3.5 Екскурсія раніше за реєстрацію замовника
SELECT N'Екскурсія раніше реєстрації замовника' AS CheckName, COUNT(*) AS Violations
FROM dbo.Excursions AS e
JOIN dbo.Customers  AS c ON c.CustomerID = e.CustomerID
WHERE CAST(e.StartDateTime AS DATE) < c.RegisteredDate;

-- 3.6 Рахунки на скасовані екскурсії
SELECT N'Рахунки на скасовані екскурсії' AS CheckName, COUNT(*) AS Violations
FROM dbo.Invoices   AS i
JOIN dbo.Excursions AS e ON e.ExcursionID = i.ExcursionID
WHERE e.Status = N'Cancelled';

-- 3.7 Переплата по рахунках
SELECT N'Переплата по рахунку' AS CheckName, COUNT(*) AS Violations
FROM dbo.Invoices AS i
JOIN (SELECT InvoiceID, SUM(Amount) AS Paid FROM dbo.Payments GROUP BY InvoiceID) AS p
  ON p.InvoiceID = i.InvoiceID
WHERE p.Paid > i.Amount;

-- 3.8 Платіж раніше за дату рахунку
SELECT N'Платіж раніше рахунку' AS CheckName, COUNT(*) AS Violations
FROM dbo.Payments AS p
JOIN dbo.Invoices AS i ON i.InvoiceID = p.InvoiceID
WHERE p.PaymentDate < i.InvoiceDate;

-- 3.9 Статус рахунку не відповідає сумі платежів
SELECT N'Невірний статус рахунку' AS CheckName, COUNT(*) AS Violations
FROM dbo.Invoices AS i
OUTER APPLY (SELECT ISNULL(SUM(Amount), 0) AS Paid FROM dbo.Payments WHERE InvoiceID = i.InvoiceID) AS p
WHERE i.Status <> CASE WHEN p.Paid >= i.Amount THEN N'Paid'
                       WHEN p.Paid > 0         THEN N'PartiallyPaid'
                       ELSE N'Unpaid' END;

/* ---------- 4. Аналіз якості та розподілу ---------- */
-- 4.1 Екскурсії по роках і статусах
SELECT YEAR(StartDateTime) AS [Year], Status, COUNT(*) AS Cnt, SUM(TotalPrice) AS Revenue
FROM dbo.Excursions
GROUP BY YEAR(StartDateTime), Status
ORDER BY [Year], Status;

-- 4.2 Сезонність: екскурсії по місяцях року
SELECT MONTH(StartDateTime) AS [Month], COUNT(*) AS Cnt
FROM dbo.Excursions
GROUP BY MONTH(StartDateTime)
ORDER BY [Month];

-- 4.3 Топ-10 популярних маршрутів
SELECT TOP (10) r.RouteName, COUNT(*) AS Cnt
FROM dbo.Excursions AS e JOIN dbo.Routes AS r ON r.RouteID = e.RouteID
GROUP BY r.RouteName
ORDER BY Cnt DESC;

-- 4.4 Кількість екскурсій на замовника (розподіл)
SELECT Bucket, COUNT(*) AS Customers
FROM (SELECT c.CustomerID,
             CASE WHEN ISNULL(x.Cnt, 0) = 0  THEN N'0'
                  WHEN x.Cnt <= 2            THEN N'1-2'
                  WHEN x.Cnt <= 5            THEN N'3-5'
                  WHEN x.Cnt <= 10           THEN N'6-10'
                  ELSE N'10+' END AS Bucket
      FROM dbo.Customers AS c
      LEFT JOIN (SELECT CustomerID, COUNT(*) AS Cnt FROM dbo.Excursions GROUP BY CustomerID) AS x
        ON x.CustomerID = c.CustomerID) AS t
GROUP BY Bucket
ORDER BY Bucket;

-- 4.5 Структура платежів за способами оплати
SELECT PaymentMethod, COUNT(*) AS Cnt, SUM(Amount) AS Total
FROM dbo.Payments GROUP BY PaymentMethod ORDER BY Total DESC;

/* ---------- 5. Тестування продуктивності на великих обсягах ---------- */
SET STATISTICS TIME ON;
SET STATISTICS IO ON;

-- 5.1 Виручка по місяцях 2025 року (агрегація 100+ тис. рядків)
SELECT YEAR(StartDateTime) AS Y, MONTH(StartDateTime) AS M, COUNT(*) AS Cnt, SUM(TotalPrice) AS Revenue
FROM dbo.Excursions
WHERE StartDateTime >= '2025-01-01' AND StartDateTime < '2026-01-01' AND Status = N'Completed'
GROUP BY YEAR(StartDateTime), MONTH(StartDateTime)
ORDER BY Y, M;

-- 5.2 Довідка великого замовника
EXEC dbo.usp_CustomerStatement @CustomerID = 1;

-- 5.3 Популярність маршрутів за 5 років
EXEC dbo.usp_RoutePopularity @DateFrom = '2021-11-01', @DateTo = '2026-10-31', @TopN = 20;

-- 5.4 Фінансовий звіт за місяць
EXEC dbo.usp_MonthlyFinancialReport @Year = 2026, @Month = 7;

SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
