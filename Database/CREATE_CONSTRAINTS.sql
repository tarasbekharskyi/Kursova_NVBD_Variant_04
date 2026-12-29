/* ============================================================================
   Файл 3/6: обмеження цілісності (UNIQUE, CHECK, FOREIGN KEY)
   Запускати ПЕРЕД генерацією даних — тоді всі дані перевіряються обмеженнями.
   ============================================================================ */
USE ExcursionsDB;
GO

/* ---------- UNIQUE ---------- */
ALTER TABLE dbo.Cities          ADD CONSTRAINT UQ_Cities_Name          UNIQUE (CityName);
ALTER TABLE dbo.RouteCategories ADD CONSTRAINT UQ_RouteCategories_Name UNIQUE (CategoryName);
ALTER TABLE dbo.Routes          ADD CONSTRAINT UQ_Routes_Name          UNIQUE (RouteName);
ALTER TABLE dbo.BusModels       ADD CONSTRAINT UQ_BusModels            UNIQUE (Manufacturer, ModelName);
ALTER TABLE dbo.Buses           ADD CONSTRAINT UQ_Buses_Plate          UNIQUE (PlateNumber);
ALTER TABLE dbo.Drivers         ADD CONSTRAINT UQ_Drivers_License      UNIQUE (LicenseNumber);
ALTER TABLE dbo.Invoices        ADD CONSTRAINT UQ_Invoices_Number      UNIQUE (InvoiceNumber);
GO
/* Email унікальний, але може бути порожнім (відфільтрований унікальний індекс) */
CREATE UNIQUE NONCLUSTERED INDEX UX_Customers_Email
    ON dbo.Customers (Email) WHERE Email IS NOT NULL;
GO

/* ---------- CHECK ---------- */
ALTER TABLE dbo.Routes ADD
    CONSTRAINT CK_Routes_Distance CHECK (DistanceKm > 0),
    CONSTRAINT CK_Routes_Duration CHECK (DurationHours > 0 AND DurationHours <= 72),
    CONSTRAINT CK_Routes_Price    CHECK (BasePricePerPerson > 0);

ALTER TABLE dbo.BusModels ADD
    CONSTRAINT CK_BusModels_Capacity CHECK (Capacity BETWEEN 8 AND 100);

ALTER TABLE dbo.Buses ADD
    CONSTRAINT CK_Buses_Year   CHECK (ManufactureYear BETWEEN 1990 AND 2100),
    CONSTRAINT CK_Buses_Status CHECK (Status IN (N'Active', N'InRepair', N'Retired'));

ALTER TABLE dbo.Drivers ADD
    CONSTRAINT CK_Drivers_Category CHECK (LicenseCategory IN (N'D', N'D1', N'DE')),
    CONSTRAINT CK_Drivers_HireAge  CHECK (HireDate >= DATEADD(YEAR, 18, BirthDate));

ALTER TABLE dbo.Customers ADD
    CONSTRAINT CK_Customers_Type CHECK (CustomerType IN ('P', 'C'));

ALTER TABLE dbo.Excursions ADD
    CONSTRAINT CK_Excursions_Passengers CHECK (PassengersCount > 0),
    CONSTRAINT CK_Excursions_Price      CHECK (TotalPrice > 0),
    CONSTRAINT CK_Excursions_Dates      CHECK (EndDateTime > StartDateTime),
    CONSTRAINT CK_Excursions_Duration   CHECK (EndDateTime <= DATEADD(DAY, 3, StartDateTime)),
    CONSTRAINT CK_Excursions_Status     CHECK (Status IN (N'Planned', N'Completed', N'Cancelled'));

ALTER TABLE dbo.Invoices ADD
    CONSTRAINT CK_Invoices_Amount CHECK (Amount > 0),
    CONSTRAINT CK_Invoices_Due    CHECK (DueDate >= InvoiceDate),
    CONSTRAINT CK_Invoices_Status CHECK (Status IN (N'Unpaid', N'PartiallyPaid', N'Paid'));

ALTER TABLE dbo.Payments ADD
    CONSTRAINT CK_Payments_Amount CHECK (Amount > 0),
    CONSTRAINT CK_Payments_Method CHECK (PaymentMethod IN (N'Cash', N'Card', N'BankTransfer', N'Online'));
GO

/* ---------- FOREIGN KEY ---------- */
ALTER TABLE dbo.Routes ADD
    CONSTRAINT FK_Routes_Category    FOREIGN KEY (CategoryID)        REFERENCES dbo.RouteCategories (CategoryID),
    CONSTRAINT FK_Routes_Departure   FOREIGN KEY (DepartureCityID)   REFERENCES dbo.Cities (CityID),
    CONSTRAINT FK_Routes_Destination FOREIGN KEY (DestinationCityID) REFERENCES dbo.Cities (CityID);

ALTER TABLE dbo.Buses ADD
    CONSTRAINT FK_Buses_Model FOREIGN KEY (BusModelID) REFERENCES dbo.BusModels (BusModelID);

ALTER TABLE dbo.Customers ADD
    CONSTRAINT FK_Customers_City FOREIGN KEY (CityID) REFERENCES dbo.Cities (CityID);

ALTER TABLE dbo.Excursions ADD
    CONSTRAINT FK_Excursions_Route    FOREIGN KEY (RouteID)    REFERENCES dbo.Routes (RouteID),
    CONSTRAINT FK_Excursions_Bus      FOREIGN KEY (BusID)      REFERENCES dbo.Buses (BusID),
    CONSTRAINT FK_Excursions_Driver   FOREIGN KEY (DriverID)   REFERENCES dbo.Drivers (DriverID),
    CONSTRAINT FK_Excursions_Customer FOREIGN KEY (CustomerID) REFERENCES dbo.Customers (CustomerID);

ALTER TABLE dbo.Invoices ADD
    CONSTRAINT FK_Invoices_Excursion FOREIGN KEY (ExcursionID) REFERENCES dbo.Excursions (ExcursionID);

ALTER TABLE dbo.Payments ADD
    CONSTRAINT FK_Payments_Invoice FOREIGN KEY (InvoiceID) REFERENCES dbo.Invoices (InvoiceID);
GO

PRINT N'Обмеження цілісності створено.';
GO
