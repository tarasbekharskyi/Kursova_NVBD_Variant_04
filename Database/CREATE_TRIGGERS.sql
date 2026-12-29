/* ============================================================================
   Файл 5/6: тригери для складних бізнес-правил
   Запускати ПІСЛЯ генерації даних та створення індексів
   (щоб не гальмувати масове завантаження 600 тис. рядків).

   БП-1  Автобус не може бути на двох екскурсіях одночасно
   БП-2  Шофер не може бути на двох екскурсіях одночасно
   БП-3  Кількість пасажирів <= місткість автобуса
   БП-4  Нову (Planned) екскурсію можна призначити лише на справний автобус
         та активного шофера; екскурсія не раніше дати купівлі авто / найму шофера
   БП-5  Не можна виставити рахунок на скасовану екскурсію;
         сума рахунків по екскурсії <= вартості екскурсії
   БП-6  Сума платежів по рахунку <= суми рахунку; дата платежу >= дати рахунку
   БП-7  Статус рахунку (Unpaid / PartiallyPaid / Paid) оновлюється автоматично
   ============================================================================ */
USE ExcursionsDB;
GO

/* ---------- БП-1, БП-2: перетин у часі ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Excursions_CheckOverlap
ON dbo.Excursions
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(BusID) OR UPDATE(DriverID) OR UPDATE(StartDateTime)
            OR UPDATE(EndDateTime) OR UPDATE(Status))
        RETURN;

    -- Тривалість екскурсії обмежена CHECK-ом (<= 3 доби), тому достатньо
    -- дивитися на екскурсії, що почалися не раніше ніж за 3 доби до початку нової.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Excursions AS e
          ON  e.BusID = i.BusID
          AND e.ExcursionID <> i.ExcursionID
          AND e.Status <> N'Cancelled'
          AND e.StartDateTime >= DATEADD(DAY, -3, i.StartDateTime)
          AND e.StartDateTime <  i.EndDateTime
          AND e.EndDateTime   >  i.StartDateTime
        WHERE i.Status <> N'Cancelled')
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50001, N'Автобус вже зайнятий на іншій екскурсії в цей час.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Excursions AS e
          ON  e.DriverID = i.DriverID
          AND e.ExcursionID <> i.ExcursionID
          AND e.Status <> N'Cancelled'
          AND e.StartDateTime >= DATEADD(DAY, -3, i.StartDateTime)
          AND e.StartDateTime <  i.EndDateTime
          AND e.EndDateTime   >  i.StartDateTime
        WHERE i.Status <> N'Cancelled')
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50002, N'Шофер вже зайнятий на іншій екскурсії в цей час.', 1;
    END;
END;
GO

/* ---------- БП-3, БП-4: місткість, статуси, дати ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Excursions_CheckRules
ON dbo.Excursions
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Buses     AS b ON b.BusID = i.BusID
        JOIN dbo.BusModels AS m ON m.BusModelID = b.BusModelID
        WHERE i.PassengersCount > m.Capacity)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50003, N'Кількість пасажирів перевищує місткість автобуса.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Buses AS b ON b.BusID = i.BusID
        WHERE i.Status = N'Planned' AND b.Status <> N'Active')
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'Автобус не в робочому стані — призначити на нову екскурсію неможливо.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Drivers AS d ON d.DriverID = i.DriverID
        WHERE i.Status = N'Planned' AND d.IsActive = 0)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50005, N'Шофер не працює в компанії — призначити на нову екскурсію неможливо.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Buses   AS b ON b.BusID = i.BusID
        JOIN dbo.Drivers AS d ON d.DriverID = i.DriverID
        WHERE CAST(i.StartDateTime AS DATE) < b.PurchaseDate
           OR CAST(i.StartDateTime AS DATE) < d.HireDate)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50006, N'Екскурсія раніше за дату купівлі автобуса або дату прийняття шофера на роботу.', 1;
    END;
END;
GO

/* ---------- БП-5: рахунки ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Invoices_CheckRules
ON dbo.Invoices
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Зміна лише статусу (її робить тригер платежів) не потребує перевірок
    IF NOT (UPDATE(Amount) OR UPDATE(ExcursionID))
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Excursions AS e ON e.ExcursionID = i.ExcursionID
        WHERE e.Status = N'Cancelled')
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50007, N'Не можна виставити рахунок на скасовану екскурсію.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM (SELECT DISTINCT ExcursionID FROM inserted) AS x
        JOIN dbo.Excursions AS e ON e.ExcursionID = x.ExcursionID
        CROSS APPLY (SELECT SUM(inv.Amount) AS Total
                     FROM dbo.Invoices AS inv
                     WHERE inv.ExcursionID = x.ExcursionID) AS s
        WHERE s.Total > e.TotalPrice)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50008, N'Сума рахунків по екскурсії перевищує її вартість.', 1;
    END;
END;
GO

/* ---------- БП-6, БП-7: платежі + автоматичний статус рахунку ---------- */
CREATE OR ALTER TRIGGER dbo.trg_Payments_ValidateAndSync
ON dbo.Payments
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @affected TABLE (InvoiceID INT PRIMARY KEY);

    INSERT INTO @affected (InvoiceID)
    SELECT InvoiceID FROM inserted
    UNION
    SELECT InvoiceID FROM deleted;

    -- Дата платежу не раніше дати рахунку
    IF EXISTS (
        SELECT 1
        FROM inserted AS p
        JOIN dbo.Invoices AS inv ON inv.InvoiceID = p.InvoiceID
        WHERE p.PaymentDate < inv.InvoiceDate)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50009, N'Дата платежу не може бути раніше за дату рахунку.', 1;
    END;

    -- Переплата заборонена
    IF EXISTS (
        SELECT 1
        FROM @affected AS a
        JOIN dbo.Invoices AS inv ON inv.InvoiceID = a.InvoiceID
        CROSS APPLY (SELECT ISNULL(SUM(p.Amount), 0) AS Paid
                     FROM dbo.Payments AS p
                     WHERE p.InvoiceID = a.InvoiceID) AS s
        WHERE s.Paid > inv.Amount)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50010, N'Сума платежів перевищує суму рахунку.', 1;
    END;

    -- Автоматичне оновлення статусу рахунку
    UPDATE inv
    SET inv.Status = CASE
                        WHEN s.Paid >= inv.Amount THEN N'Paid'
                        WHEN s.Paid > 0           THEN N'PartiallyPaid'
                        ELSE N'Unpaid'
                     END
    FROM dbo.Invoices AS inv
    JOIN @affected AS a ON a.InvoiceID = inv.InvoiceID
    CROSS APPLY (SELECT ISNULL(SUM(p.Amount), 0) AS Paid
                 FROM dbo.Payments AS p
                 WHERE p.InvoiceID = inv.InvoiceID) AS s;
END;
GO

PRINT N'Тригери створено.';
GO
