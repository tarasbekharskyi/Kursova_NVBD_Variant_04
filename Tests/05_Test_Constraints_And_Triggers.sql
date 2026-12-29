/* ============================================================================
   Тестування обмежень цілісності й тригерів (розділ «Тестування» методички).
   Кожен тест виконується всередині транзакції, яку скасовано, тому дані
   НЕ змінюються. PASS = система відхилила некоректну дію очікуваною помилкою.
   ============================================================================ */
USE ExcursionsDB;
SET NOCOUNT ON;

DECLARE @res TABLE (TestID INT IDENTITY(1,1), Category NVARCHAR(40), TestName NVARCHAR(200),
                    Expected NVARCHAR(100), Actual NVARCHAR(400), Result NVARCHAR(4));

-- Ресурси для тестів: справний автобус, активний шофер
DECLARE @bus INT = (SELECT TOP (1) BusID FROM dbo.Buses WHERE Status = N'Active' ORDER BY BusID);
DECLARE @drv INT = (SELECT TOP (1) DriverID FROM dbo.Drivers WHERE IsActive = 1 ORDER BY DriverID);
DECLARE @id INT;

/* 1. CHECK: від’ємна сума платежу */
BEGIN TRY
    BEGIN TRAN;
    UPDATE dbo.Payments SET Amount = -1 WHERE PaymentID = 1;
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'CHECK', N'Платіж із від’ємною сумою', N'Помилка 547', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'CHECK', N'Платіж із від’ємною сумою', N'Помилка 547', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 547 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 2. CHECK: екскурсія з нульовою кількістю пасажирів */
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Excursions (RouteID, BusID, DriverID, CustomerID, StartDateTime, EndDateTime, PassengersCount, TotalPrice, Status)
    VALUES (1, @bus, @drv, 1, '2030-01-01 08:00', '2030-01-01 12:00', 0, 100, N'Planned');
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'CHECK', N'Екскурсія з 0 пасажирів', N'Помилка 547', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'CHECK', N'Екскурсія з 0 пасажирів', N'Помилка 547', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 547 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 3. CHECK: кінець екскурсії раніше за початок */
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Excursions (RouteID, BusID, DriverID, CustomerID, StartDateTime, EndDateTime, PassengersCount, TotalPrice, Status)
    VALUES (1, @bus, @drv, 1, '2030-01-01 12:00', '2030-01-01 08:00', 5, 100, N'Planned');
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'CHECK', N'Кінець раніше за початок', N'Помилка 547', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'CHECK', N'Кінець раніше за початок', N'Помилка 547', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 547 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 4. UNIQUE: дублікат державного номера автобуса */
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Buses (PlateNumber, BusModelID, ManufactureYear, PurchaseDate, Status)
    SELECT TOP (1) PlateNumber, BusModelID, ManufactureYear, PurchaseDate, Status FROM dbo.Buses;
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'UNIQUE', N'Дублікат номера автобуса', N'Помилка 2627', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'UNIQUE', N'Дублікат номера автобуса', N'Помилка 2627', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 2627 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 5. FOREIGN KEY: неіснуючий маршрут */
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Excursions (RouteID, BusID, DriverID, CustomerID, StartDateTime, EndDateTime, PassengersCount, TotalPrice, Status)
    VALUES (999999, @bus, @drv, 1, '2030-01-01 08:00', '2030-01-01 12:00', 5, 100, N'Planned');
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'FOREIGN KEY', N'Екскурсія з неіснуючим маршрутом', N'Помилка 547', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'FOREIGN KEY', N'Екскурсія з неіснуючим маршрутом', N'Помилка 547', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 547 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 6. Тригер: пасажирів більше за місткість автобуса (помилка 50003) */
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_CreateExcursion @RouteID = 1, @BusID = @bus, @DriverID = @drv, @CustomerID = 1,
         @StartDateTime = '2030-06-01 08:00', @PassengersCount = 500, @ExcursionID = @id OUTPUT;
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Пасажирів більше за місткість', N'Помилка 50003', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Пасажирів більше за місткість', N'Помилка 50003', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 50003 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 7. Тригер: той самий автобус і шофер у той самий час (помилки 50001/50002) */
BEGIN TRY
    BEGIN TRAN;
    DECLARE @b2 INT, @d2 INT, @t2 DATETIME2(0), @c2 INT, @r2 INT;
    SELECT TOP (1) @b2 = e.BusID, @d2 = e.DriverID, @t2 = e.StartDateTime, @c2 = e.CustomerID, @r2 = e.RouteID
    FROM dbo.Excursions AS e
    JOIN dbo.Buses AS b ON b.BusID = e.BusID AND b.Status = N'Active'
    JOIN dbo.Drivers AS d ON d.DriverID = e.DriverID AND d.IsActive = 1
    WHERE e.Status = N'Completed'
    ORDER BY e.ExcursionID DESC;
    EXEC dbo.usp_CreateExcursion @RouteID = @r2, @BusID = @b2, @DriverID = @d2, @CustomerID = @c2,
         @StartDateTime = @t2, @PassengersCount = 10, @ExcursionID = @id OUTPUT;
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Перетин автобуса й шофера в часі', N'Помилка 50001 або 50002', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Перетин автобуса й шофера в часі', N'Помилка 50001 або 50002', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() IN (50001, 50002) THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 8. Тригер: переплата по оплаченому рахунку (помилка 50010) */
BEGIN TRY
    BEGIN TRAN;
    DECLARE @inv INT = (SELECT TOP (1) InvoiceID FROM dbo.Invoices WHERE Status = N'Paid' ORDER BY InvoiceID);
    EXEC dbo.usp_RegisterPayment @InvoiceID = @inv, @Amount = 1000, @PaymentMethod = N'Cash';
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Переплата по рахунку', N'Помилка 50010', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Переплата по рахунку', N'Помилка 50010', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 50010 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

/* 9. Тригер: рахунок на скасовану екскурсію (помилка 50007) */
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Invoices (InvoiceNumber, ExcursionID, InvoiceDate, DueDate, Amount, Status)
    SELECT TOP (1) N'TEST-0001', ExcursionID, '2026-01-01', '2026-01-15', 100, N'Unpaid'
    FROM dbo.Excursions WHERE Status = N'Cancelled';
    ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Рахунок на скасовану екскурсію', N'Помилка 50007', N'Помилки не було', N'FAIL');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    INSERT @res (Category, TestName, Expected, Actual, Result)
    VALUES (N'Тригер', N'Рахунок на скасовану екскурсію', N'Помилка 50007', LEFT(ERROR_MESSAGE(), 400),
            CASE WHEN ERROR_NUMBER() = 50007 THEN N'PASS' ELSE N'FAIL' END);
END CATCH;

SELECT TestID, Category, TestName, Expected, Actual, Result FROM @res ORDER BY TestID;
SELECT SUM(CASE WHEN Result = N'PASS' THEN 1 ELSE 0 END) AS Passed, COUNT(*) AS Total FROM @res;
