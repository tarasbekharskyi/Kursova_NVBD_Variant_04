/* ============================================================================
   Валідація обчислень у кубі ExcursionsCube (вимога методички: «Валідація
   обчислень у кубі»).

   ІДЕЯ: одні й ті самі показники за 2025 рік рахуємо двома шляхами:
     ЧАСТИНА A — звичайним SQL прямо за таблицями сховища ExcursionsDW;
     ЧАСТИНА B — MDX-запитами до куба.
   Якщо куб побудовано правильно, значення збігаються до копійки.

   ЯК ЗАПУСТИТИ
     A) SSMS → New Query (звичайний запит, підключення до Database Engine) → виконати цей файл до рядка
        «ЧАСТИНА B». Отримаєте таблицю з 8 рядків (колонка SqlValue).
     B) SSMS → Connect → Analysis Services (server DESKTOP-NJFJP6I) → правий клік на базі
        ExcursionsCube → New Query → MDX. Вставте ПО ОДНОМУ три запити з частини B
        (виділіть запит → Execute). Куб має бути оброблений (Process).
   Порівняйте значення і занесіть у таблицю пояснювальної записки.
   ============================================================================ */

/* ============================ ЧАСТИНА A (SQL) ============================ */
USE ExcursionsDW;
GO
SET NOCOUNT ON;

SELECT N'1. Revenue (виручка виконаних екскурсій)' AS Metric,
       CAST(SUM(CASE WHEN f.StatusKey = 2 THEN f.TotalPrice ELSE 0 END) AS DECIMAL(18,2)) AS SqlValue
FROM dbo.FactExcursions AS f JOIN dbo.DimDate AS d ON d.DateKey = f.DateKey
WHERE d.CalendarYear = 2025
UNION ALL
SELECT N'2. Excursions Count (усі екскурсії)', COUNT(*)
FROM dbo.FactExcursions AS f JOIN dbo.DimDate AS d ON d.DateKey = f.DateKey
WHERE d.CalendarYear = 2025
UNION ALL
SELECT N'3. Passengers (пасажири)', SUM(f.PassengersCount)
FROM dbo.FactExcursions AS f JOIN dbo.DimDate AS d ON d.DateKey = f.DateKey
WHERE d.CalendarYear = 2025
UNION ALL
SELECT N'4. Unique Customers (унікальні замовники)', COUNT(DISTINCT c.CustomerID)
FROM dbo.FactExcursions AS f
JOIN dbo.DimDate     AS d ON d.DateKey = f.DateKey
JOIN dbo.DimCustomer AS c ON c.CustomerKey = f.CustomerKey
WHERE d.CalendarYear = 2025
UNION ALL
SELECT N'5. Unique Buses (унікальні автобуси)', COUNT(DISTINCT f.BusKey)
FROM dbo.FactExcursions AS f JOIN dbo.DimDate AS d ON d.DateKey = f.DateKey
WHERE d.CalendarYear = 2025
UNION ALL
SELECT N'6. Occupancy Pct, % (Passengers / Seats Offered)',
       CAST(100.0 * SUM(f.PassengersCount) / SUM(f.SeatsOffered) AS DECIMAL(18,2))
FROM dbo.FactExcursions AS f JOIN dbo.DimDate AS d ON d.DateKey = f.DateKey
WHERE d.CalendarYear = 2025
UNION ALL
SELECT N'7. Invoiced Amount (рахунки за датою рахунку)', SUM(i.Amount)
FROM dbo.FactInvoices AS i JOIN dbo.DimDate AS d ON d.DateKey = i.InvoiceDateKey
WHERE d.CalendarYear = 2025
UNION ALL
SELECT N'8. Payments Amount (платежі за датою платежу)', SUM(p.Amount)
FROM dbo.FactPayments AS p JOIN dbo.DimDate AS d ON d.DateKey = p.PaymentDateKey
WHERE d.CalendarYear = 2025;
GO

/* ============================ ЧАСТИНА B (MDX) ============================
   Виконувати в вікні MDX, підключеному до Analysis Services. Нижче — у коментарі,
   щоб файл можна було запускати цілком у вікні SQL.

   ---- Запит B1 (показники 1–6) ----
   SELECT { [Measures].[Revenue], [Measures].[Excursions Count], [Measures].[Passengers],
            [Measures].[Unique Customers], [Measures].[Unique Buses], [Measures].[Occupancy Pct] } ON COLUMNS
   FROM [ExcursionsCube]
   WHERE ( [Date].[Year].&[2025] );

   ---- Запит B2 (показник 7: рахунки за роллю «Invoice Date») ----
   SELECT { [Measures].[Invoiced Amount] } ON COLUMNS
   FROM [ExcursionsCube]
   WHERE ( [Invoice Date].[Year].&[2025] );

   ---- Запит B3 (показник 8: платежі за роллю «Payment Date») ----
   SELECT { [Measures].[Payments Amount] } ON COLUMNS
   FROM [ExcursionsCube]
   WHERE ( [Payment Date].[Year].&[2025] );

   ПРИМІТКИ
   * Occupancy Pct у кубі показується як частка (0.0%), тому порівнюйте з рядком 6 SQL-частини
     (там значення у відсотках: 100 × Passengers / Seats Offered).
   * Якщо MDX повертає помилку «member not found» для [Year].&[2025], виконайте
       SELECT [Date].[Year].[Year].Members ON 0 FROM [ExcursionsCube]
     і подивіться, як саме записано ключ року.
   ============================================================================ */

/* ---------------------------------------------------------------------------
   ПЕРЕВІРЕНІ РЕЗУЛЬТАТИ (2025 рік): SQL за сховищем і MDX за кубом збіглися
   Revenue            2 166 260 905,12   (у кубі 2 166 260 905, підтверджено звітом R5)
   Excursions Count   131 453
   Passengers         3 614 880
   Unique Customers   77 157
   Unique Buses       600
   Occupancy Pct      71,22 %            (у кубі 0,7122)
   Invoiced Amount    2 169 697 439,32
   Payments Amount    2 073 489 670,09
   Знімки екранів: Documentation/Screenshots/13_*, 14_*
--------------------------------------------------------------------------- */
