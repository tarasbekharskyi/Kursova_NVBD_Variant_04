/* ============================================================================
   Перевірка коректності ETL: звірка джерела (ExcursionsDB) і сховища (ExcursionsDW),
   перевірка SCD Type 2 та похідних колонок. PASS = фактичне значення збігається
   з очікуваним.
   ============================================================================ */
USE ExcursionsDW;
SET NOCOUNT ON;

CREATE TABLE #r (ID INT IDENTITY(1,1), CheckName NVARCHAR(200), Expected NVARCHAR(50), Actual NVARCHAR(50));

/* --- A. Звірка обсягів і сум --- */
INSERT #r (CheckName, Expected, Actual) VALUES
(N'Кількість екскурсій',
 CAST((SELECT COUNT(*) FROM ExcursionsDB.dbo.Excursions) AS NVARCHAR(50)),
 CAST((SELECT COUNT(*) FROM dbo.FactExcursions) AS NVARCHAR(50))),
(N'Кількість рахунків',
 CAST((SELECT COUNT(*) FROM ExcursionsDB.dbo.Invoices) AS NVARCHAR(50)),
 CAST((SELECT COUNT(*) FROM dbo.FactInvoices) AS NVARCHAR(50))),
(N'Кількість платежів',
 CAST((SELECT COUNT(*) FROM ExcursionsDB.dbo.Payments) AS NVARCHAR(50)),
 CAST((SELECT COUNT(*) FROM dbo.FactPayments) AS NVARCHAR(50))),
(N'Сума виставлених рахунків',
 CAST((SELECT SUM(Amount) FROM ExcursionsDB.dbo.Invoices) AS NVARCHAR(50)),
 CAST((SELECT SUM(Amount) FROM dbo.FactInvoices) AS NVARCHAR(50))),
(N'Сума платежів',
 CAST((SELECT SUM(Amount) FROM ExcursionsDB.dbo.Payments) AS NVARCHAR(50)),
 CAST((SELECT SUM(Amount) FROM dbo.FactPayments) AS NVARCHAR(50))),
(N'Виручка виконаних екскурсій',
 CAST((SELECT SUM(TotalPrice) FROM ExcursionsDB.dbo.Excursions WHERE Status = N'Completed') AS NVARCHAR(50)),
 CAST((SELECT SUM(TotalPrice) FROM dbo.FactExcursions WHERE StatusKey = 2) AS NVARCHAR(50))),
(N'Кількість пасажирів',
 CAST((SELECT SUM(CAST(PassengersCount AS BIGINT)) FROM ExcursionsDB.dbo.Excursions) AS NVARCHAR(50)),
 CAST((SELECT SUM(CAST(PassengersCount AS BIGINT)) FROM dbo.FactExcursions) AS NVARCHAR(50))),
(N'Замовників (унікальних CustomerID)',
 CAST((SELECT COUNT(*) FROM ExcursionsDB.dbo.Customers) AS NVARCHAR(50)),
 CAST((SELECT COUNT(DISTINCT CustomerID) FROM dbo.DimCustomer WHERE CustomerID > 0) AS NVARCHAR(50))),
(N'Маршрутів',
 CAST((SELECT COUNT(*) FROM ExcursionsDB.dbo.Routes) AS NVARCHAR(50)),
 CAST((SELECT COUNT(*) FROM dbo.DimRoute WHERE RouteID > 0) AS NVARCHAR(50))),
(N'Автобусів',
 CAST((SELECT COUNT(*) FROM ExcursionsDB.dbo.Buses) AS NVARCHAR(50)),
 CAST((SELECT COUNT(*) FROM dbo.DimBus WHERE BusID > 0) AS NVARCHAR(50))),
(N'Шоферів',
 CAST((SELECT COUNT(*) FROM ExcursionsDB.dbo.Drivers) AS NVARCHAR(50)),
 CAST((SELECT COUNT(*) FROM dbo.DimDriver WHERE DriverID > 0) AS NVARCHAR(50)));

/* --- B. Перевірки, де очікується 0 порушень --- */
INSERT #r (CheckName, Expected, Actual) VALUES
(N'Факти з невідомими ключами (-1 / 0)', N'0',
 CAST((SELECT COUNT(*) FROM dbo.FactExcursions
       WHERE RouteKey = -1 OR BusKey = -1 OR DriverKey = -1 OR CustomerKey = -1 OR StatusKey = 0) AS NVARCHAR(50))),
(N'SCD2: замовники без рівно однієї поточної версії', N'0',
 CAST((SELECT COUNT(*) FROM (SELECT CustomerID FROM dbo.DimCustomer WHERE CustomerID > 0
                             GROUP BY CustomerID HAVING SUM(CAST(IsCurrent AS INT)) <> 1) AS x) AS NVARCHAR(50))),
(N'SCD2: версії замовника, що перетинаються в часі', N'0',
 CAST((SELECT COUNT(*) FROM dbo.DimCustomer AS a
       JOIN dbo.DimCustomer AS b ON b.CustomerID = a.CustomerID AND a.CustomerKey < b.CustomerKey
       WHERE a.CustomerID > 0 AND a.ValidFrom <= b.ValidTo AND b.ValidFrom <= a.ValidTo) AS NVARCHAR(50))),
(N'SCD2: екскурсія прив’язана до версії, що не діяла на її дату', N'0',
 CAST((SELECT COUNT(*) FROM dbo.FactExcursions AS f
       JOIN dbo.DimCustomer AS c ON c.CustomerKey = f.CustomerKey
       JOIN dbo.DimDate AS d ON d.DateKey = f.DateKey
       WHERE d.FullDate < c.ValidFrom OR d.FullDate > c.ValidTo) AS NVARCHAR(50))),
(N'Derived Column: OccupancyPct порахований неправильно', N'0',
 CAST((SELECT COUNT(*) FROM dbo.FactExcursions
       WHERE ABS(OccupancyPct - CAST(PassengersCount * 100.0 / SeatsOffered AS DECIMAL(5,2))) > 0.01) AS NVARCHAR(50))),
(N'Derived Column: DistanceBand не відповідає відстані', N'0',
 CAST((SELECT COUNT(*) FROM dbo.DimRoute
       WHERE RouteID > 0 AND DistanceBand <> CASE WHEN DistanceKm < 50 THEN N'Міська'
                                                  WHEN DistanceKm < 150 THEN N'Приміська'
                                                  WHEN DistanceKm < 250 THEN N'Міжміська'
                                                  ELSE N'Далека' END) AS NVARCHAR(50))),
(N'Derived Column: CapacityClass не відповідає місткості', N'0',
 CAST((SELECT COUNT(*) FROM dbo.DimBus
       WHERE BusID > 0 AND CapacityClass <> CASE WHEN Capacity <= 20 THEN N'Мікроавтобус'
                                                 WHEN Capacity <= 35 THEN N'Середній'
                                                 ELSE N'Великий' END) AS NVARCHAR(50))),
(N'Derived Column: DebtAmount ≠ Amount − PaidAmount', N'0',
 CAST((SELECT COUNT(*) FROM dbo.FactInvoices WHERE DebtAmount <> Amount - PaidAmount) AS NVARCHAR(50))),
(N'Дубльовані екскурсії у факті', N'0',
 CAST((SELECT COUNT(*) FROM (SELECT ExcursionID FROM dbo.FactExcursions
                             GROUP BY ExcursionID HAVING COUNT(*) > 1) AS x) AS NVARCHAR(50)));

SELECT ID, CheckName, Expected, Actual,
       CASE WHEN Expected = Actual THEN N'PASS' ELSE N'FAIL' END AS Result
FROM #r ORDER BY ID;

SELECT SUM(CASE WHEN Expected = Actual THEN 1 ELSE 0 END) AS Passed, COUNT(*) AS Total FROM #r;
DROP TABLE #r;
