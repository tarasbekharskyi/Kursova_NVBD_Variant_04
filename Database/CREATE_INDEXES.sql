/* ============================================================================
   Додатковий файл: індекси для оптимізації типових запитів.
   Запускати ПІСЛЯ генерації даних (швидше будувати індекс на готових даних).
   Кластеризовані індекси = первинні ключі (див. CREATE_TABLES.sql).
   ============================================================================ */
USE ExcursionsDB;
GO

/* ---------- Excursions ---------- */
-- Звіти за період, фінансові звіти
CREATE NONCLUSTERED INDEX IX_Excursions_Start
    ON dbo.Excursions (StartDateTime)
    INCLUDE (RouteID, CustomerID, PassengersCount, TotalPrice, Status);

-- Перевірка перетину в часі + графік автобуса
CREATE NONCLUSTERED INDEX IX_Excursions_Bus_Start
    ON dbo.Excursions (BusID, StartDateTime)
    INCLUDE (EndDateTime, Status);

-- Перевірка перетину в часі + завантаженість водія
CREATE NONCLUSTERED INDEX IX_Excursions_Driver_Start
    ON dbo.Excursions (DriverID, StartDateTime)
    INCLUDE (EndDateTime, Status);

-- Довідка замовника
CREATE NONCLUSTERED INDEX IX_Excursions_Customer_Start
    ON dbo.Excursions (CustomerID, StartDateTime)
    INCLUDE (RouteID, TotalPrice, Status);

-- Популярність маршрутів
CREATE NONCLUSTERED INDEX IX_Excursions_Route_Start
    ON dbo.Excursions (RouteID, StartDateTime)
    INCLUDE (PassengersCount, TotalPrice, Status);

/* ---------- Invoices ---------- */
CREATE NONCLUSTERED INDEX IX_Invoices_Excursion
    ON dbo.Invoices (ExcursionID) INCLUDE (Amount, Status);

CREATE NONCLUSTERED INDEX IX_Invoices_Date
    ON dbo.Invoices (InvoiceDate) INCLUDE (Amount, Status, DueDate);

-- Пошук боржників (неоплачені / частково оплачені рахунки)
CREATE NONCLUSTERED INDEX IX_Invoices_Debt
    ON dbo.Invoices (DueDate) INCLUDE (ExcursionID, Amount)
    WHERE Status <> N'Paid';

/* ---------- Payments ---------- */
CREATE NONCLUSTERED INDEX IX_Payments_Invoice
    ON dbo.Payments (InvoiceID) INCLUDE (Amount, PaymentDate);

CREATE NONCLUSTERED INDEX IX_Payments_Date
    ON dbo.Payments (PaymentDate) INCLUDE (Amount, PaymentMethod);

/* ---------- Довідники ---------- */
CREATE NONCLUSTERED INDEX IX_Customers_City     ON dbo.Customers (CityID);
CREATE NONCLUSTERED INDEX IX_Customers_Name     ON dbo.Customers (CustomerName);
CREATE NONCLUSTERED INDEX IX_Routes_Category    ON dbo.Routes (CategoryID);
CREATE NONCLUSTERED INDEX IX_Routes_Destination ON dbo.Routes (DestinationCityID);
CREATE NONCLUSTERED INDEX IX_Buses_Model        ON dbo.Buses (BusModelID);
CREATE NONCLUSTERED INDEX IX_Drivers_Name       ON dbo.Drivers (LastName, FirstName);
GO

PRINT N'Індекси створено.';
GO
