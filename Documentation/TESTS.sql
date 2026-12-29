/* ============================================================================
   Тестування (розділ «Тестування» методички)
   A. Обмеження цілісності та тригери  — кожен тест ПОВИНЕН завершитись помилкою
   B. Коректність ETL-перетворень       — звірка джерело / сховище
   Усі тести безпечні: зміни скасовуються, випадково вставлені рядки видаляються.
   Результат: таблиця зі стовпцем Result (PASS / FAIL).
   ============================================================================ */
USE ExcursionsDB;
SET NOCOUNT ON;

IF OBJECT_ID('tempdb..#R') IS NOT NULL DROP TABLE #R;
CREATE TABLE #R
(
    TestNo   INT IDENTITY(1,1),
    Area     NVARCHAR(30),
    TestName NVARCHAR(200),
    Result   NVARCHAR(10),
    Details  NVARCHAR(500)
);

DECLARE @b INT, @d INT, @t DATETIME2(0), @c INT, @r INT, @id INT, @inv INT;

/* ===================== A. ОБМЕЖЕННЯ ЦІЛІСНОСТІ ===================== */

-- A1. CHECK: від'ємна сума платежу
BEGIN TRY
    BEGIN TRAN;
    UPDATE dbo.Payments SET Amount = -1 WHERE PaymentID = 1;
    ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'CHECK: від’ємна сума платежу', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'CHECK: від’ємна сума платежу',
            CASE WHEN ERROR_NUMBER() = 547 THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

-- A2. CHECK: кінець екскурсії не пізніше початку
BEGIN TRY
    BEGIN TRAN;
    UPDATE dbo.Excursions SET EndDateTime = StartDateTime WHERE ExcursionID = 1;
    ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'CHECK: кінець екскурсії = початок', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'CHECK: кінець екскурсії = початок',
            CASE WHEN ERROR_NUMBER() = 547 THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

-- A3. FOREIGN KEY: неіснуючий замовник
BEGIN TRY
    INSERT dbo.Excursions (RouteID, BusID, DriverID, CustomerID, StartDateTime, EndDateTime,
                           PassengersCount, TotalPrice, Status)
    VALUES (1, 1, 1, 999999999, '2030-01-01 08:00', '2030-01-01 12:00', 10, 1000, N'Planned');
    DELETE FROM dbo.Excursions WHERE CustomerID = 999999999;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'FOREIGN KEY: неіснуючий замовник', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'FOREIGN KEY: неіснуючий замовник',
            CASE WHEN ERROR_NUMBER() = 547 THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

-- A4. UNIQUE: повторна назва міста
BEGIN TRY
    INSERT dbo.Cities (CityName, Region) VALUES (N'Львів', N'Тест');
    DELETE FROM dbo.Cities WHERE Region = N'Тест';
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'UNIQUE: повторна назва міста', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Обмеження', N'UNIQUE: повторна назва міста',
            CASE WHEN ERROR_NUMBER() = 2627 THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

/* ===================== A. ТРИГЕРИ (бізнес-правила) ===================== */

-- A5. БП-3: пасажирів більше за місткість автобуса
BEGIN TRY
    BEGIN TRAN;
    UPDATE dbo.Excursions SET PassengersCount = 999 WHERE ExcursionID = 1;
    ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-3: пасажирів > місткості', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-3: пасажирів > місткості',
            CASE WHEN ERROR_NUMBER() = 50003 THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

-- A6. БП-1/2: той самий автобус і шофер у той самий час
SELECT TOP (1) @b = e.BusID, @d = e.DriverID, @t = e.StartDateTime, @c = e.CustomerID, @r = e.RouteID
FROM dbo.Excursions AS e
JOIN dbo.Buses   AS bs ON bs.BusID = e.BusID
JOIN dbo.Drivers AS dr ON dr.DriverID = e.DriverID
WHERE e.Status = N'Completed' AND bs.Status = N'Active' AND dr.IsActive = 1
ORDER BY e.ExcursionID DESC;

BEGIN TRY
    EXEC dbo.usp_CreateExcursion @RouteID = @r, @BusID = @b, @DriverID = @d, @CustomerID = @c,
                                 @StartDateTime = @t, @PassengersCount = 10, @ExcursionID = @id OUTPUT;
    DELETE FROM dbo.Excursions WHERE ExcursionID = @id;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-1/2: перетин автобуса й шофера у часі', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-1/2: перетин автобуса й шофера у часі',
            CASE WHEN ERROR_NUMBER() IN (50001, 50002) THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

-- A7. БП-6: переплата по оплаченому рахунку
SET @inv = (SELECT TOP (1) InvoiceID FROM dbo.Invoices WHERE Status = N'Paid' ORDER BY InvoiceID);
BEGIN TRY
    EXEC dbo.usp_RegisterPayment @InvoiceID = @inv, @Amount = 1000, @PaymentMethod = N'Cash',
                                 @PaymentDate = '2026-10-31';
    DELETE FROM dbo.Payments
    WHERE PaymentID = (SELECT MAX(PaymentID) FROM dbo.Payments WHERE InvoiceID = @inv);
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-6: переплата по рахунку', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-6: переплата по рахунку',
            CASE WHEN ERROR_NUMBER() = 50010 THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

-- A8. БП-6: дата платежу раніше за дату рахунку
SET @inv = (SELECT TOP (1) InvoiceID FROM dbo.Invoices WHERE Status = N'Unpaid' ORDER BY InvoiceID DESC);
BEGIN TRY
    EXEC dbo.usp_RegisterPayment @InvoiceID = @inv, @Amount = 1, @PaymentMethod = N'Cash',
                                 @PaymentDate = '2000-01-01';
    DELETE FROM dbo.Payments
    WHERE PaymentID = (SELECT MAX(PaymentID) FROM dbo.Payments WHERE InvoiceID = @inv);
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-6: платіж раніше за рахунок', N'FAIL', N'Помилки не було');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #R (Area, TestName, Result, Details)
    VALUES (N'Тригери', N'БП-6: платіж раніше за рахунок',
            CASE WHEN ERROR_NUMBER() = 50009 THEN N'PASS' ELSE N'FAIL' END, LEFT(ERROR_MESSAGE(), 500));
END CATCH;

/* ===================== B. КОРЕКТНІСТЬ ETL ===================== */

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Кількість екскурсій: джерело = FactExcursions',
       CASE WHEN a = b THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'сховище ', a, N', джерело ', b)
FROM (SELECT (SELECT COUNT_BIG(*) FROM ExcursionsDW.dbo.FactExcursions) AS a,
             (SELECT COUNT_BIG(*) FROM ExcursionsDB.dbo.Excursions)     AS b) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Кількість платежів: джерело = FactPayments',
       CASE WHEN a = b THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'сховище ', a, N', джерело ', b)
FROM (SELECT (SELECT COUNT_BIG(*) FROM ExcursionsDW.dbo.FactPayments) AS a,
             (SELECT COUNT_BIG(*) FROM ExcursionsDB.dbo.Payments)     AS b) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Кількість рахунків: джерело = FactInvoices',
       CASE WHEN a = b THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'сховище ', a, N', джерело ', b)
FROM (SELECT (SELECT COUNT_BIG(*) FROM ExcursionsDW.dbo.FactInvoices) AS a,
             (SELECT COUNT_BIG(*) FROM ExcursionsDB.dbo.Invoices)     AS b) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Сума платежів: FactPayments = джерело',
       CASE WHEN a = b THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'сховище ', a, N', джерело ', b)
FROM (SELECT (SELECT SUM(Amount) FROM ExcursionsDW.dbo.FactPayments) AS a,
             (SELECT SUM(Amount) FROM ExcursionsDB.dbo.Payments)     AS b) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Сума рахунків: FactInvoices = джерело',
       CASE WHEN a = b THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'сховище ', a, N', джерело ', b)
FROM (SELECT (SELECT SUM(Amount) FROM ExcursionsDW.dbo.FactInvoices) AS a,
             (SELECT SUM(Amount) FROM ExcursionsDB.dbo.Invoices)     AS b) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Aggregate: PaidAmount у FactInvoices = сума платежів',
       CASE WHEN a = b THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'сховище ', a, N', джерело ', b)
FROM (SELECT (SELECT SUM(PaidAmount) FROM ExcursionsDW.dbo.FactInvoices) AS a,
             (SELECT SUM(Amount)     FROM ExcursionsDB.dbo.Payments)     AS b) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Lookup: немає «невідомих» ключів у фактах (очікується 0)',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'знайдено ', a)
FROM (SELECT (SELECT COUNT(*) FROM ExcursionsDW.dbo.FactExcursions
               WHERE RouteKey = -1 OR BusKey = -1 OR DriverKey = -1 OR CustomerKey = -1 OR StatusKey = 0)
           + (SELECT COUNT(*) FROM ExcursionsDW.dbo.FactPayments
               WHERE CustomerKey = -1 OR RouteKey = -1 OR PaymentMethodKey = 0)
           + (SELECT COUNT(*) FROM ExcursionsDW.dbo.FactInvoices
               WHERE CustomerKey = -1 OR RouteKey = -1 OR InvoiceStatusKey = 0) AS a) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'SCD2: рівно одна поточна версія на замовника (очікується 0 порушень)',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'порушень ', a)
FROM (SELECT COUNT(*) AS a
      FROM (SELECT CustomerID FROM ExcursionsDW.dbo.DimCustomer
            WHERE CustomerID > 0
            GROUP BY CustomerID
            HAVING SUM(CAST(IsCurrent AS INT)) <> 1) AS y) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'SCD2: версії замовника не перетинаються (очікується 0)',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'порушень ', a)
FROM (SELECT COUNT(*) AS a
      FROM ExcursionsDW.dbo.DimCustomer AS v1
      JOIN ExcursionsDW.dbo.DimCustomer AS v2
        ON  v2.CustomerID = v1.CustomerID
        AND v2.ValidFrom  > v1.ValidFrom
        AND v2.ValidFrom <= v1.ValidTo
      WHERE v1.CustomerID > 0) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Derived Column: DateKey відповідає даті екскурсії (очікується 0 розбіжностей)',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'розбіжностей ', a)
FROM (SELECT COUNT(*) AS a
      FROM ExcursionsDW.dbo.FactExcursions AS f
      JOIN ExcursionsDB.dbo.Excursions AS e ON e.ExcursionID = f.ExcursionID
      WHERE f.DateKey <> YEAR(e.StartDateTime) * 10000 + MONTH(e.StartDateTime) * 100 + DAY(e.StartDateTime)) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Derived Column: OccupancyPct = пасажири / місця (очікується 0 розбіжностей)',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'розбіжностей ', a)
FROM (SELECT COUNT(*) AS a
      FROM ExcursionsDW.dbo.FactExcursions
      WHERE ABS(OccupancyPct - 100.0 * PassengersCount / SeatsOffered) > 0.01) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Derived Column: DistanceBand відповідає відстані (очікується 0)',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'розбіжностей ', a)
FROM (SELECT COUNT(*) AS a
      FROM ExcursionsDW.dbo.DimRoute
      WHERE RouteID > 0
        AND DistanceBand <> CASE WHEN DistanceKm < 50  THEN N'Міська'
                                 WHEN DistanceKm < 150 THEN N'Приміська'
                                 WHEN DistanceKm < 250 THEN N'Міжміська'
                                 ELSE N'Далека' END) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Derived Column: PriceTier відповідає ціні (очікується 0)',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'розбіжностей ', a)
FROM (SELECT COUNT(*) AS a
      FROM ExcursionsDW.dbo.DimRoute
      WHERE RouteID > 0
        AND PriceTier <> CASE WHEN BasePricePerPerson < 400 THEN N'Економ'
                              WHEN BasePricePerPerson < 700 THEN N'Стандарт'
                              ELSE N'Преміум' END) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Union All: замовники без email = записи в ErrorRows',
       CASE WHEN a = b THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'ErrorRows ', a, N', джерело ', b)
FROM (SELECT (SELECT COUNT(*) FROM ExcursionsDW.etl.ErrorRows WHERE ErrorType = N'Missing email') AS a,
             (SELECT COUNT(*) FROM ExcursionsDB.dbo.Customers WHERE Email IS NULL)                AS b) AS x;

INSERT #R (Area, TestName, Result, Details)
SELECT N'ETL', N'Контроль якості: усі звірки обсягів IsMatch = 1 в останньому запуску',
       CASE WHEN a = 0 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'невідповідностей ', a)
FROM (SELECT COUNT(*) AS a
      FROM ExcursionsDW.etl.DqRowCounts
      WHERE AuditID = (SELECT MAX(AuditID) FROM ExcursionsDW.etl.DqRowCounts)
        AND IsMatch = 0) AS x;

/* ===================== РЕЗУЛЬТАТ ===================== */
SELECT TestNo, Area, TestName, Result, Details FROM #R ORDER BY TestNo;
SELECT Result, COUNT(*) AS Tests FROM #R GROUP BY Result;
