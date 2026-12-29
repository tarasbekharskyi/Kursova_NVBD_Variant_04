/* ============================================================================
   Файл 6/6: збережені процедури та функції
   Звіти варіанта 4 (OLTP-версії; пізніше ті самі звіти робимо над кубом у SSRS):
     1. Список екскурсій за період з вартістю   -> usp_GetExcursionsByPeriod
     2. Графік використання автобусів           -> usp_BusUtilizationReport, usp_BusSchedule, fn_BusUtilization
     3. Фінансовий звіт за місяць               -> usp_MonthlyFinancialReport
     4. Довідка замовника                       -> usp_CustomerStatement
     5. Аналіз популярності маршрутів           -> usp_RoutePopularity
   Додатково: usp_OverdueInvoices, usp_CreateExcursion, usp_RegisterPayment,
              fn_InvoicePaidAmount
   ============================================================================ */
USE ExcursionsDB;
GO

/* ========================= ФУНКЦІЇ ========================= */

-- Сума, сплачена по рахунку
CREATE OR ALTER FUNCTION dbo.fn_InvoicePaidAmount (@InvoiceID INT)
RETURNS DECIMAL(12,2)
AS
BEGIN
    RETURN (SELECT ISNULL(SUM(Amount), 0) FROM dbo.Payments WHERE InvoiceID = @InvoiceID);
END;
GO

-- Завантаженість автобуса: % днів періоду, коли автобус виконував екскурсії
CREATE OR ALTER FUNCTION dbo.fn_BusUtilization (@BusID INT, @DateFrom DATE, @DateTo DATE)
RETURNS DECIMAL(5,2)
AS
BEGIN
    DECLARE @days INT = DATEDIFF(DAY, @DateFrom, @DateTo) + 1;
    IF @days <= 0 RETURN 0;

    DECLARE @used INT;
    SELECT @used = COUNT(DISTINCT CAST(StartDateTime AS DATE))
    FROM dbo.Excursions
    WHERE BusID = @BusID
      AND Status = N'Completed'
      AND StartDateTime >= @DateFrom
      AND StartDateTime <  DATEADD(DAY, 1, @DateTo);

    RETURN CAST(100.0 * @used / @days AS DECIMAL(5,2));
END;
GO

/* ========================= ЗВІТНІ ПРОЦЕДУРИ ========================= */

-- 1. Список екскурсій за період з вартістю
CREATE OR ALTER PROCEDURE dbo.usp_GetExcursionsByPeriod
    @DateFrom DATE,
    @DateTo   DATE,
    @RouteID  INT          = NULL,
    @Status   NVARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @DateFrom > @DateTo
        THROW 50020, N'Дата початку періоду пізніша за дату завершення.', 1;

    SELECT  e.ExcursionID,
            e.StartDateTime,
            e.EndDateTime,
            r.RouteName,
            rc.CategoryName,
            cu.CustomerName,
            b.PlateNumber,
            CONCAT(d.LastName, N' ', d.FirstName) AS DriverName,
            e.PassengersCount,
            e.TotalPrice,
            e.Status
    FROM dbo.Excursions       AS e
    JOIN dbo.Routes           AS r  ON r.RouteID = e.RouteID
    JOIN dbo.RouteCategories  AS rc ON rc.CategoryID = r.CategoryID
    JOIN dbo.Customers        AS cu ON cu.CustomerID = e.CustomerID
    JOIN dbo.Buses            AS b  ON b.BusID = e.BusID
    JOIN dbo.Drivers          AS d  ON d.DriverID = e.DriverID
    WHERE e.StartDateTime >= @DateFrom
      AND e.StartDateTime <  DATEADD(DAY, 1, @DateTo)
      AND (@RouteID IS NULL OR e.RouteID = @RouteID)
      AND (@Status  IS NULL OR e.Status  = @Status)
    ORDER BY e.StartDateTime, e.ExcursionID;

    -- Підсумок за вибраний період
    SELECT  COUNT(*)                         AS ExcursionsCount,
            ISNULL(SUM(e.PassengersCount),0) AS TotalPassengers,
            ISNULL(SUM(e.TotalPrice),0)      AS TotalPrice
    FROM dbo.Excursions AS e
    WHERE e.StartDateTime >= @DateFrom
      AND e.StartDateTime <  DATEADD(DAY, 1, @DateTo)
      AND (@RouteID IS NULL OR e.RouteID = @RouteID)
      AND (@Status  IS NULL OR e.Status  = @Status);
END;
GO

-- 2a. Завантаженість усіх автобусів за період
CREATE OR ALTER PROCEDURE dbo.usp_BusUtilizationReport
    @DateFrom DATE,
    @DateTo   DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF @DateFrom > @DateTo
        THROW 50021, N'Дата початку періоду пізніша за дату завершення.', 1;

    DECLARE @days INT = DATEDIFF(DAY, @DateFrom, @DateTo) + 1;

    SELECT  b.BusID,
            b.PlateNumber,
            CONCAT(m.Manufacturer, N' ', m.ModelName) AS BusModel,
            m.Capacity,
            COUNT(e.ExcursionID)                                AS TripsCount,
            COUNT(DISTINCT CAST(e.StartDateTime AS DATE))       AS DaysUsed,
            CAST(100.0 * COUNT(DISTINCT CAST(e.StartDateTime AS DATE)) / @days AS DECIMAL(5,2)) AS UtilizationPct,
            CAST(ISNULL(SUM(DATEDIFF(MINUTE, e.StartDateTime, e.EndDateTime)), 0) / 60.0 AS DECIMAL(10,1)) AS HoursOnRoad,
            ISNULL(SUM(e.PassengersCount), 0)                   AS PassengersCarried
    FROM dbo.Buses     AS b
    JOIN dbo.BusModels AS m ON m.BusModelID = b.BusModelID
    LEFT JOIN dbo.Excursions AS e
           ON  e.BusID = b.BusID
           AND e.Status = N'Completed'
           AND e.StartDateTime >= @DateFrom
           AND e.StartDateTime <  DATEADD(DAY, 1, @DateTo)
    GROUP BY b.BusID, b.PlateNumber, m.Manufacturer, m.ModelName, m.Capacity
    ORDER BY UtilizationPct DESC, b.BusID;
END;
GO

-- 2b. Графік (розклад) одного автобуса за період
CREATE OR ALTER PROCEDURE dbo.usp_BusSchedule
    @BusID    INT,
    @DateFrom DATE,
    @DateTo   DATE
AS
BEGIN
    SET NOCOUNT ON;

    SELECT  CAST(e.StartDateTime AS DATE) AS WorkDate,
            e.StartDateTime,
            e.EndDateTime,
            r.RouteName,
            CONCAT(d.LastName, N' ', d.FirstName) AS DriverName,
            e.PassengersCount,
            e.Status
    FROM dbo.Excursions AS e
    JOIN dbo.Routes     AS r ON r.RouteID = e.RouteID
    JOIN dbo.Drivers    AS d ON d.DriverID = e.DriverID
    WHERE e.BusID = @BusID
      AND e.StartDateTime >= @DateFrom
      AND e.StartDateTime <  DATEADD(DAY, 1, @DateTo)
    ORDER BY e.StartDateTime;

    SELECT dbo.fn_BusUtilization(@BusID, @DateFrom, @DateTo) AS UtilizationPct;
END;
GO

-- 3. Фінансовий звіт за місяць
CREATE OR ALTER PROCEDURE dbo.usp_MonthlyFinancialReport
    @Year  INT,
    @Month TINYINT
AS
BEGIN
    SET NOCOUNT ON;

    IF @Month NOT BETWEEN 1 AND 12
        THROW 50022, N'Номер місяця має бути в діапазоні 1–12.', 1;

    DECLARE @From DATE = DATEFROMPARTS(@Year, @Month, 1);
    DECLARE @Next DATE = DATEADD(MONTH, 1, @From);

    -- Підсумкові показники місяця
    SELECT  @Year  AS [Year],
            @Month AS [Month],
            (SELECT COUNT(*) FROM dbo.Excursions
              WHERE Status = N'Completed' AND StartDateTime >= @From AND StartDateTime < @Next) AS CompletedExcursions,
            (SELECT COUNT(*) FROM dbo.Excursions
              WHERE Status = N'Cancelled' AND StartDateTime >= @From AND StartDateTime < @Next) AS CancelledExcursions,
            (SELECT ISNULL(SUM(TotalPrice), 0) FROM dbo.Excursions
              WHERE Status = N'Completed' AND StartDateTime >= @From AND StartDateTime < @Next) AS EarnedRevenue,
            (SELECT ISNULL(SUM(Amount), 0) FROM dbo.Invoices
              WHERE InvoiceDate >= @From AND InvoiceDate < @Next)                               AS InvoicedAmount,
            (SELECT ISNULL(SUM(Amount), 0) FROM dbo.Payments
              WHERE PaymentDate >= @From AND PaymentDate < @Next)                               AS PaymentsReceived,
            (SELECT ISNULL(SUM(Amount), 0) FROM dbo.Invoices WHERE InvoiceDate < @Next)
          - (SELECT ISNULL(SUM(Amount), 0) FROM dbo.Payments WHERE PaymentDate < @Next)         AS OutstandingDebtAtMonthEnd;

    -- Надходження за способами оплати
    SELECT  PaymentMethod,
            COUNT(*)    AS PaymentsCount,
            SUM(Amount) AS TotalAmount
    FROM dbo.Payments
    WHERE PaymentDate >= @From AND PaymentDate < @Next
    GROUP BY PaymentMethod
    ORDER BY TotalAmount DESC;

    -- Виручка за категоріями маршрутів
    SELECT  rc.CategoryName,
            COUNT(*)           AS ExcursionsCount,
            SUM(e.TotalPrice)  AS Revenue
    FROM dbo.Excursions      AS e
    JOIN dbo.Routes          AS r  ON r.RouteID = e.RouteID
    JOIN dbo.RouteCategories AS rc ON rc.CategoryID = r.CategoryID
    WHERE e.Status = N'Completed' AND e.StartDateTime >= @From AND e.StartDateTime < @Next
    GROUP BY rc.CategoryName
    ORDER BY Revenue DESC;
END;
GO

-- 4. Довідка замовника
CREATE OR ALTER PROCEDURE dbo.usp_CustomerStatement
    @CustomerID INT,
    @DateFrom   DATE = NULL,
    @DateTo     DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerID = @CustomerID)
        THROW 50023, N'Замовника з таким ідентифікатором не знайдено.', 1;

    -- Дані замовника
    SELECT  c.CustomerID,
            c.CustomerName,
            CASE c.CustomerType WHEN 'P' THEN N'Фізична особа' ELSE N'Організація' END AS CustomerTypeName,
            c.Phone, c.Email, ci.CityName, c.RegisteredDate
    FROM dbo.Customers AS c
    JOIN dbo.Cities    AS ci ON ci.CityID = c.CityID
    WHERE c.CustomerID = @CustomerID;

    -- Деталізація: екскурсії, рахунки, оплати
    SELECT  e.ExcursionID,
            e.StartDateTime,
            r.RouteName,
            e.PassengersCount,
            e.TotalPrice,
            e.Status                              AS ExcursionStatus,
            i.InvoiceNumber,
            i.Amount                              AS InvoiceAmount,
            ISNULL(p.Paid, 0)                     AS PaidAmount,
            ISNULL(i.Amount, 0) - ISNULL(p.Paid, 0) AS DebtAmount,
            i.Status                              AS InvoiceStatus
    INTO #CustomerDetails
    FROM dbo.Excursions AS e
    JOIN dbo.Routes     AS r ON r.RouteID = e.RouteID
    LEFT JOIN dbo.Invoices AS i ON i.ExcursionID = e.ExcursionID
    OUTER APPLY (SELECT SUM(pay.Amount) AS Paid
                 FROM dbo.Payments AS pay
                 WHERE pay.InvoiceID = i.InvoiceID) AS p
    WHERE e.CustomerID = @CustomerID
      AND (@DateFrom IS NULL OR e.StartDateTime >= @DateFrom)
      AND (@DateTo   IS NULL OR e.StartDateTime <  DATEADD(DAY, 1, @DateTo));

    SELECT * FROM #CustomerDetails ORDER BY StartDateTime;

    -- Підсумок
    SELECT  COUNT(*)                                                    AS ExcursionsCount,
            SUM(CASE WHEN ExcursionStatus = N'Completed' THEN 1 ELSE 0 END) AS CompletedCount,
            ISNULL(SUM(InvoiceAmount), 0)                               AS TotalInvoiced,
            ISNULL(SUM(PaidAmount), 0)                                  AS TotalPaid,
            ISNULL(SUM(DebtAmount), 0)                                  AS TotalDebt
    FROM #CustomerDetails;

    DROP TABLE #CustomerDetails;
END;
GO

-- 5. Аналіз популярності маршрутів
CREATE OR ALTER PROCEDURE dbo.usp_RoutePopularity
    @DateFrom DATE,
    @DateTo   DATE,
    @TopN     INT = 20
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (@TopN)
            r.RouteID,
            r.RouteName,
            rc.CategoryName,
            COUNT(*)                                  AS ExcursionsCount,
            SUM(e.PassengersCount)                    AS TotalPassengers,
            CAST(AVG(e.PassengersCount * 1.0) AS DECIMAL(6,1)) AS AvgPassengers,
            SUM(e.TotalPrice)                         AS Revenue,
            RANK() OVER (ORDER BY COUNT(*) DESC)      AS PopularityRank
    FROM dbo.Excursions      AS e
    JOIN dbo.Routes          AS r  ON r.RouteID = e.RouteID
    JOIN dbo.RouteCategories AS rc ON rc.CategoryID = r.CategoryID
    WHERE e.Status = N'Completed'
      AND e.StartDateTime >= @DateFrom
      AND e.StartDateTime <  DATEADD(DAY, 1, @DateTo)
    GROUP BY r.RouteID, r.RouteName, rc.CategoryName
    ORDER BY ExcursionsCount DESC, r.RouteID;
END;
GO

/* ========================= ДОДАТКОВІ ПРОЦЕДУРИ ========================= */

-- Прострочені рахунки (борги замовників) станом на дату
CREATE OR ALTER PROCEDURE dbo.usp_OverdueInvoices
    @AsOfDate DATE = NULL,
    @MinDays  INT  = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET @AsOfDate = ISNULL(@AsOfDate, CAST(GETDATE() AS DATE));

    SELECT  i.InvoiceNumber,
            cu.CustomerName,
            cu.Phone,
            i.InvoiceDate,
            i.DueDate,
            i.Amount,
            ISNULL(p.Paid, 0)               AS PaidAmount,
            i.Amount - ISNULL(p.Paid, 0)    AS DebtAmount,
            DATEDIFF(DAY, i.DueDate, @AsOfDate) AS DaysOverdue
    FROM dbo.Invoices   AS i
    JOIN dbo.Excursions AS e  ON e.ExcursionID = i.ExcursionID
    JOIN dbo.Customers  AS cu ON cu.CustomerID = e.CustomerID
    OUTER APPLY (SELECT SUM(pay.Amount) AS Paid
                 FROM dbo.Payments AS pay
                 WHERE pay.InvoiceID = i.InvoiceID
                   AND pay.PaymentDate <= @AsOfDate) AS p
    WHERE i.Status <> N'Paid'
      AND i.DueDate < @AsOfDate
      AND DATEDIFF(DAY, i.DueDate, @AsOfDate) >= @MinDays
      AND i.Amount - ISNULL(p.Paid, 0) > 0
    ORDER BY DaysOverdue DESC, DebtAmount DESC;
END;
GO

-- Створення екскурсії з автоматичним розрахунком кінця та вартості
CREATE OR ALTER PROCEDURE dbo.usp_CreateExcursion
    @RouteID         INT,
    @BusID           INT,
    @DriverID        INT,
    @CustomerID      INT,
    @StartDateTime   DATETIME2(0),
    @PassengersCount SMALLINT,
    @ExcursionID     INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @End   DATETIME2(0);
    DECLARE @Price DECIMAL(12,2);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT  @End   = DATEADD(MINUTE, CAST(DurationHours * 60 AS INT), @StartDateTime),
                @Price = CAST(ROUND(@PassengersCount * BasePricePerPerson, 2) AS DECIMAL(12,2))
        FROM dbo.Routes
        WHERE RouteID = @RouteID AND IsActive = 1;

        IF @End IS NULL
            THROW 50030, N'Маршрут не знайдено або він неактивний.', 1;

        -- Перетини, місткість та статуси перевіряють тригери
        INSERT INTO dbo.Excursions
            (RouteID, BusID, DriverID, CustomerID, StartDateTime, EndDateTime,
             PassengersCount, TotalPrice, Status)
        VALUES
            (@RouteID, @BusID, @DriverID, @CustomerID, @StartDateTime, @End,
             @PassengersCount, @Price, N'Planned');

        SET @ExcursionID = SCOPE_IDENTITY();

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Реєстрація платежу (статус рахунку оновить тригер)
CREATE OR ALTER PROCEDURE dbo.usp_RegisterPayment
    @InvoiceID     INT,
    @Amount        DECIMAL(12,2),
    @PaymentMethod NVARCHAR(20),
    @PaymentDate   DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM dbo.Invoices WHERE InvoiceID = @InvoiceID)
            THROW 50031, N'Рахунок не знайдено.', 1;

        INSERT INTO dbo.Payments (InvoiceID, PaymentDate, Amount, PaymentMethod)
        VALUES (@InvoiceID, ISNULL(@PaymentDate, CAST(GETDATE() AS DATE)), @Amount, @PaymentMethod);

        COMMIT TRANSACTION;

        SELECT InvoiceID, InvoiceNumber, Amount, Status,
               dbo.fn_InvoicePaidAmount(InvoiceID) AS PaidAmount
        FROM dbo.Invoices
        WHERE InvoiceID = @InvoiceID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

PRINT N'Процедури та функції створено.';
GO
