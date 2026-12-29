/* ============================================================================
   Файл 2/6: створення таблиць (структура + первинні ключі)
   Зовнішні ключі, CHECK та UNIQUE — у CREATE_CONSTRAINTS.sql
   ============================================================================ */
USE ExcursionsDB;
GO

/* ---------- Довідники ---------- */

CREATE TABLE dbo.Cities
(
    CityID    INT IDENTITY(1,1) NOT NULL,
    CityName  NVARCHAR(100)     NOT NULL,
    Region    NVARCHAR(100)     NOT NULL,
    CONSTRAINT PK_Cities PRIMARY KEY CLUSTERED (CityID)
);
GO

CREATE TABLE dbo.RouteCategories
(
    CategoryID    INT IDENTITY(1,1) NOT NULL,
    CategoryName  NVARCHAR(100)     NOT NULL,
    Description   NVARCHAR(300)     NULL,
    CONSTRAINT PK_RouteCategories PRIMARY KEY CLUSTERED (CategoryID)
);
GO

CREATE TABLE dbo.Routes
(
    RouteID             INT IDENTITY(1,1) NOT NULL,
    RouteName           NVARCHAR(200)     NOT NULL,
    CategoryID          INT               NOT NULL,
    DepartureCityID     INT               NOT NULL,
    DestinationCityID   INT               NOT NULL,
    DistanceKm          DECIMAL(7,1)      NOT NULL,
    DurationHours       DECIMAL(4,1)      NOT NULL,
    BasePricePerPerson  DECIMAL(10,2)     NOT NULL,   -- базова ціна за 1 особу, грн
    IsActive            BIT               NOT NULL CONSTRAINT DF_Routes_IsActive DEFAULT (1),
    CONSTRAINT PK_Routes PRIMARY KEY CLUSTERED (RouteID)
);
GO

CREATE TABLE dbo.BusModels
(
    BusModelID    INT IDENTITY(1,1) NOT NULL,
    Manufacturer  NVARCHAR(50)      NOT NULL,
    ModelName     NVARCHAR(80)      NOT NULL,
    Capacity      SMALLINT          NOT NULL,         -- кількість пасажирських місць
    CONSTRAINT PK_BusModels PRIMARY KEY CLUSTERED (BusModelID)
);
GO

CREATE TABLE dbo.Buses
(
    BusID            INT IDENTITY(1,1) NOT NULL,
    PlateNumber      NVARCHAR(12)      NOT NULL,      -- державний номер
    BusModelID       INT               NOT NULL,
    ManufactureYear  SMALLINT          NOT NULL,
    PurchaseDate     DATE              NOT NULL,
    Status           NVARCHAR(20)      NOT NULL CONSTRAINT DF_Buses_Status DEFAULT (N'Active'),
    CONSTRAINT PK_Buses PRIMARY KEY CLUSTERED (BusID)
);
GO

CREATE TABLE dbo.Drivers
(
    DriverID         INT IDENTITY(1,1) NOT NULL,
    LastName         NVARCHAR(60)      NOT NULL,
    FirstName        NVARCHAR(50)      NOT NULL,
    MiddleName       NVARCHAR(60)      NULL,
    BirthDate        DATE              NOT NULL,
    LicenseNumber    NVARCHAR(12)      NOT NULL,
    LicenseCategory  NVARCHAR(3)       NOT NULL,      -- D, D1, DE
    HireDate         DATE              NOT NULL,
    Phone            NVARCHAR(20)      NULL,
    IsActive         BIT               NOT NULL CONSTRAINT DF_Drivers_IsActive DEFAULT (1),
    CONSTRAINT PK_Drivers PRIMARY KEY CLUSTERED (DriverID)
);
GO

CREATE TABLE dbo.Customers
(
    CustomerID      INT IDENTITY(1,1) NOT NULL,
    CustomerType    CHAR(1)           NOT NULL,       -- P = фізособа, C = організація
    CustomerName    NVARCHAR(200)     NOT NULL,       -- ПІБ або назва організації
    Phone           NVARCHAR(20)      NULL,
    Email           NVARCHAR(120)     NULL,
    CityID          INT               NOT NULL,
    RegisteredDate  DATE              NOT NULL CONSTRAINT DF_Customers_Reg DEFAULT (CAST(GETDATE() AS DATE)),
    CONSTRAINT PK_Customers PRIMARY KEY CLUSTERED (CustomerID)
);
GO

/* ---------- Таблиці подій (факти) ---------- */

CREATE TABLE dbo.Excursions
(
    ExcursionID      INT IDENTITY(1,1) NOT NULL,
    RouteID          INT               NOT NULL,
    BusID            INT               NOT NULL,
    DriverID         INT               NOT NULL,
    CustomerID       INT               NOT NULL,
    StartDateTime    DATETIME2(0)      NOT NULL,
    EndDateTime      DATETIME2(0)      NOT NULL,
    PassengersCount  SMALLINT          NOT NULL,
    TotalPrice       DECIMAL(12,2)     NOT NULL,
    Status           NVARCHAR(20)      NOT NULL CONSTRAINT DF_Excursions_Status DEFAULT (N'Planned'),
    CONSTRAINT PK_Excursions PRIMARY KEY CLUSTERED (ExcursionID)
);
GO

CREATE TABLE dbo.Invoices
(
    InvoiceID      INT IDENTITY(1,1) NOT NULL,
    InvoiceNumber  NVARCHAR(20)      NOT NULL,
    ExcursionID    INT               NOT NULL,
    InvoiceDate    DATE              NOT NULL,
    DueDate        DATE              NOT NULL,
    Amount         DECIMAL(12,2)     NOT NULL,
    Status         NVARCHAR(20)      NOT NULL CONSTRAINT DF_Invoices_Status DEFAULT (N'Unpaid'),
    CONSTRAINT PK_Invoices PRIMARY KEY CLUSTERED (InvoiceID)
);
GO

CREATE TABLE dbo.Payments
(
    PaymentID      INT IDENTITY(1,1) NOT NULL,
    InvoiceID      INT               NOT NULL,
    PaymentDate    DATE              NOT NULL,
    Amount         DECIMAL(12,2)     NOT NULL,
    PaymentMethod  NVARCHAR(20)      NOT NULL,
    CONSTRAINT PK_Payments PRIMARY KEY CLUSTERED (PaymentID)
);
GO

PRINT N'Таблиці створено.';
GO
