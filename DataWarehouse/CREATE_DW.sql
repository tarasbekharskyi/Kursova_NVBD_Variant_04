/* ============================================================================
   Data Warehouse ExcursionsDW (схема «зірка»)

   Таблиці фактів (3):  FactExcursions, FactInvoices, FactPayments
   Виміри (8):          DimDate, DimRoute, DimCustomer (SCD Type 2), DimBus,
                        DimDriver, DimExcursionStatus, DimInvoiceStatus, DimPaymentMethod
   Службова схема etl:  AuditLog, ErrorRows, Watermark + процедури для SSIS

   Усі виміри, крім DimCustomer, — SCD Type 1 (зміни перезаписуються).
   DimCustomer — SCD Type 2: при зміні міста/типу замовника додається новий
   рядок (ValidFrom/ValidTo/IsCurrent), старі факти лишаються з попередньою версією.
   Рядки з ключем -1 — «Невідомо» (для записів, яких Lookup не знайшов).
   ============================================================================ */
USE master;
GO

IF DB_ID(N'ExcursionsDW') IS NULL
    CREATE DATABASE ExcursionsDW COLLATE Ukrainian_CI_AS;
GO
ALTER DATABASE ExcursionsDW SET RECOVERY SIMPLE;
GO
ALTER DATABASE ExcursionsDW MODIFY FILE (NAME = N'ExcursionsDW',     SIZE = 1024MB, FILEGROWTH = 256MB);
ALTER DATABASE ExcursionsDW MODIFY FILE (NAME = N'ExcursionsDW_log', SIZE = 512MB,  FILEGROWTH = 128MB);
GO

USE ExcursionsDW;
GO
IF SCHEMA_ID(N'etl') IS NULL EXEC (N'CREATE SCHEMA etl');
GO

/* ============================================================================
   ВИМІРИ
   ============================================================================ */

/* ---------- DimDate: Рік -> Квартал -> Місяць -> День ---------- */
CREATE TABLE dbo.DimDate
(
    DateKey          INT           NOT NULL,          -- yyyymmdd
    FullDate         DATE          NOT NULL,
    CalendarYear     SMALLINT      NOT NULL,
    CalendarQuarter  TINYINT       NOT NULL,
    QuarterName      NVARCHAR(10)  NOT NULL,
    CalendarMonth    TINYINT       NOT NULL,
    MonthName        NVARCHAR(20)  NOT NULL,
    YearMonth        NVARCHAR(7)   NOT NULL,          -- yyyy-MM
    DayOfMonth       TINYINT       NOT NULL,
    DayOfWeekNo      TINYINT       NOT NULL,          -- 1 = понеділок
    DayOfWeekName    NVARCHAR(20)  NOT NULL,
    WeekOfYear       TINYINT       NOT NULL,          -- ISO-тиждень
    IsWeekend        BIT           NOT NULL,
    IsHoliday        BIT           NOT NULL,
    HolidayName      NVARCHAR(60)  NULL,
    DayType          NVARCHAR(20)  NOT NULL,          -- Робочий / Вихідний / Свято
    Season           NVARCHAR(10)  NOT NULL,
    CONSTRAINT PK_DimDate PRIMARY KEY CLUSTERED (DateKey),
    CONSTRAINT UQ_DimDate_FullDate UNIQUE (FullDate)
);
GO

;WITH Nums AS
(
    SELECT TOP (DATEDIFF(DAY, '2021-01-01', '2026-12-31') + 1)
           ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n
    FROM sys.all_columns AS a CROSS JOIN sys.all_columns AS b
)
INSERT INTO dbo.DimDate
    (DateKey, FullDate, CalendarYear, CalendarQuarter, QuarterName, CalendarMonth, MonthName,
     YearMonth, DayOfMonth, DayOfWeekNo, DayOfWeekName, WeekOfYear, IsWeekend, IsHoliday,
     HolidayName, DayType, Season)
SELECT  YEAR(x.d) * 10000 + MONTH(x.d) * 100 + DAY(x.d),
        x.d,
        YEAR(x.d),
        DATEPART(QUARTER, x.d),
        N'Q' + CAST(DATEPART(QUARTER, x.d) AS NVARCHAR(1)),
        MONTH(x.d),
        CHOOSE(MONTH(x.d), N'Січень', N'Лютий', N'Березень', N'Квітень', N'Травень', N'Червень',
                           N'Липень', N'Серпень', N'Вересень', N'Жовтень', N'Листопад', N'Грудень'),
        CONVERT(NVARCHAR(7), x.d, 126),
        DAY(x.d),
        w.dow,
        CHOOSE(w.dow, N'Понеділок', N'Вівторок', N'Середа', N'Четвер', N'Пʼятниця', N'Субота', N'Неділя'),
        DATEPART(ISO_WEEK, x.d),
        CASE WHEN w.dow >= 6 THEN 1 ELSE 0 END,
        CASE WHEN h.HName IS NULL THEN 0 ELSE 1 END,
        h.HName,
        CASE WHEN h.HName IS NOT NULL THEN N'Свято'
             WHEN w.dow >= 6          THEN N'Вихідний'
             ELSE N'Робочий' END,
        CASE WHEN MONTH(x.d) IN (12, 1, 2) THEN N'Зима'
             WHEN MONTH(x.d) IN (3, 4, 5)  THEN N'Весна'
             WHEN MONTH(x.d) IN (6, 7, 8)  THEN N'Літо'
             ELSE N'Осінь' END
FROM Nums AS nm
CROSS APPLY (SELECT DATEADD(DAY, nm.n, CAST('2021-01-01' AS DATE)) AS d) AS x
CROSS APPLY (SELECT (DATEDIFF(DAY, '19000101', x.d) % 7) + 1 AS dow) AS w          -- 1900-01-01 = понеділок
CROSS APPLY (SELECT CASE MONTH(x.d) * 100 + DAY(x.d)
                      WHEN 101  THEN N'Новий рік'
                      WHEN 308  THEN N'Міжнародний жіночий день'
                      WHEN 501  THEN N'День праці'
                      WHEN 628  THEN N'День Конституції України'
                      WHEN 824  THEN N'День Незалежності України'
                      WHEN 1225 THEN N'Різдво (25 грудня)'
                    END AS HName) AS h;      -- спрощено: лише свята з фіксованою датою
GO

/* ---------- DimRoute (SCD1) ---------- */
CREATE TABLE dbo.DimRoute
(
    RouteKey            INT IDENTITY(1,1) NOT NULL,
    RouteID             INT            NOT NULL,        -- бізнес-ключ
    RouteName           NVARCHAR(200)  NOT NULL,
    CategoryName        NVARCHAR(100)  NOT NULL,
    DepartureCity       NVARCHAR(100)  NOT NULL,
    DestinationCity     NVARCHAR(100)  NOT NULL,
    DestinationRegion   NVARCHAR(100)  NOT NULL,
    DistanceKm          DECIMAL(7,1)   NOT NULL,
    DurationHours       DECIMAL(4,1)   NOT NULL,
    BasePricePerPerson  DECIMAL(10,2)  NOT NULL,
    DistanceBand        NVARCHAR(30)   NOT NULL,        -- Derived Column у SSIS
    DurationBand        NVARCHAR(30)   NOT NULL,
    PriceTier           NVARCHAR(30)   NOT NULL,
    IsActive            BIT            NOT NULL,
    LoadDate            DATETIME2(0)   NOT NULL CONSTRAINT DF_DimRoute_Load DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimRoute PRIMARY KEY CLUSTERED (RouteKey),
    CONSTRAINT UQ_DimRoute_RouteID UNIQUE (RouteID)
);
GO

/* ---------- DimCustomer (SCD Type 2) ---------- */
CREATE TABLE dbo.DimCustomer
(
    CustomerKey       INT IDENTITY(1,1) NOT NULL,
    CustomerID        INT            NOT NULL,          -- бізнес-ключ
    CustomerName      NVARCHAR(200)  NOT NULL,
    CustomerType      CHAR(1)        NOT NULL,
    CustomerTypeName  NVARCHAR(30)   NOT NULL,
    CityName          NVARCHAR(100)  NOT NULL,          -- атрибут з історією (SCD2)
    Region            NVARCHAR(100)  NOT NULL,          -- атрибут з історією (SCD2)
    RegisteredDate    DATE           NOT NULL,
    RegistrationYear  SMALLINT       NOT NULL,
    ValidFrom         DATE           NOT NULL,
    ValidTo           DATE           NOT NULL CONSTRAINT DF_DimCustomer_ValidTo DEFAULT ('9999-12-31'),
    IsCurrent         BIT            NOT NULL CONSTRAINT DF_DimCustomer_IsCurrent DEFAULT (1),
    LoadDate          DATETIME2(0)   NOT NULL CONSTRAINT DF_DimCustomer_Load DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimCustomer PRIMARY KEY CLUSTERED (CustomerKey),
    CONSTRAINT UQ_DimCustomer_Version UNIQUE (CustomerID, ValidFrom)
);
-- лише одна поточна версія на замовника
CREATE UNIQUE NONCLUSTERED INDEX UX_DimCustomer_Current
    ON dbo.DimCustomer (CustomerID) WHERE IsCurrent = 1;
GO

/* ---------- DimBus (SCD1) ---------- */
CREATE TABLE dbo.DimBus
(
    BusKey           INT IDENTITY(1,1) NOT NULL,
    BusID            INT            NOT NULL,
    PlateNumber      NVARCHAR(12)   NOT NULL,
    Manufacturer     NVARCHAR(50)   NOT NULL,
    ModelName        NVARCHAR(80)   NOT NULL,
    BusModel         NVARCHAR(140)  NOT NULL,           -- Manufacturer + ModelName
    Capacity         SMALLINT       NOT NULL,
    CapacityClass    NVARCHAR(30)   NOT NULL,           -- Мікроавтобус / Середній / Великий
    ManufactureYear  SMALLINT       NOT NULL,
    PurchaseDate     DATE           NOT NULL,
    Status           NVARCHAR(20)   NOT NULL,
    LoadDate         DATETIME2(0)   NOT NULL CONSTRAINT DF_DimBus_Load DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimBus PRIMARY KEY CLUSTERED (BusKey),
    CONSTRAINT UQ_DimBus_BusID UNIQUE (BusID)
);
GO

/* ---------- DimDriver (SCD1) ---------- */
CREATE TABLE dbo.DimDriver
(
    DriverKey        INT IDENTITY(1,1) NOT NULL,
    DriverID         INT            NOT NULL,
    FullName         NVARCHAR(180)  NOT NULL,
    BirthDate        DATE           NOT NULL,
    LicenseCategory  NVARCHAR(3)    NOT NULL,
    HireDate         DATE           NOT NULL,
    HireYear         SMALLINT       NOT NULL,
    ExperienceBand   NVARCHAR(30)   NOT NULL,           -- стаж на дату завантаження
    IsActive         BIT            NOT NULL,
    LoadDate         DATETIME2(0)   NOT NULL CONSTRAINT DF_DimDriver_Load DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimDriver PRIMARY KEY CLUSTERED (DriverKey),
    CONSTRAINT UQ_DimDriver_DriverID UNIQUE (DriverID)
);
GO

/* ---------- Малі статичні виміри ---------- */
CREATE TABLE dbo.DimExcursionStatus
(
    StatusKey   TINYINT       NOT NULL CONSTRAINT PK_DimExcursionStatus PRIMARY KEY,
    StatusCode  NVARCHAR(20)  NOT NULL CONSTRAINT UQ_DimExcursionStatus UNIQUE,
    StatusName  NVARCHAR(40)  NOT NULL
);
CREATE TABLE dbo.DimInvoiceStatus
(
    InvoiceStatusKey  TINYINT       NOT NULL CONSTRAINT PK_DimInvoiceStatus PRIMARY KEY,
    StatusCode        NVARCHAR(20)  NOT NULL CONSTRAINT UQ_DimInvoiceStatus UNIQUE,
    StatusName        NVARCHAR(40)  NOT NULL
);
CREATE TABLE dbo.DimPaymentMethod
(
    PaymentMethodKey  TINYINT       NOT NULL CONSTRAINT PK_DimPaymentMethod PRIMARY KEY,
    MethodCode        NVARCHAR(20)  NOT NULL CONSTRAINT UQ_DimPaymentMethod UNIQUE,
    MethodName        NVARCHAR(40)  NOT NULL,
    IsCashless        BIT           NOT NULL
);
GO

INSERT INTO dbo.DimExcursionStatus (StatusKey, StatusCode, StatusName) VALUES
(0, N'Unknown',   N'Невідомо'),
(1, N'Planned',   N'Заплановано'),
(2, N'Completed', N'Виконано'),
(3, N'Cancelled', N'Скасовано');

INSERT INTO dbo.DimInvoiceStatus (InvoiceStatusKey, StatusCode, StatusName) VALUES
(0, N'Unknown',       N'Невідомо'),
(1, N'Unpaid',        N'Не оплачено'),
(2, N'PartiallyPaid', N'Частково оплачено'),
(3, N'Paid',          N'Оплачено');

INSERT INTO dbo.DimPaymentMethod (PaymentMethodKey, MethodCode, MethodName, IsCashless) VALUES
(0, N'Unknown',      N'Невідомо',          0),
(1, N'Cash',         N'Готівка',           0),
(2, N'Card',         N'Банківська картка', 1),
(3, N'BankTransfer', N'Банківський переказ', 1),
(4, N'Online',       N'Онлайн-оплата',     1);
GO

/* ---------- Рядки «Невідомо» (ключ -1) для вимірів з IDENTITY ---------- */
SET IDENTITY_INSERT dbo.DimRoute ON;
INSERT INTO dbo.DimRoute (RouteKey, RouteID, RouteName, CategoryName, DepartureCity, DestinationCity,
                          DestinationRegion, DistanceKm, DurationHours, BasePricePerPerson,
                          DistanceBand, DurationBand, PriceTier, IsActive)
VALUES (-1, -1, N'Невідомо', N'Невідомо', N'Невідомо', N'Невідомо', N'Невідомо', 0, 0, 0,
        N'Невідомо', N'Невідомо', N'Невідомо', 0);
SET IDENTITY_INSERT dbo.DimRoute OFF;

SET IDENTITY_INSERT dbo.DimCustomer ON;
INSERT INTO dbo.DimCustomer (CustomerKey, CustomerID, CustomerName, CustomerType, CustomerTypeName,
                             CityName, Region, RegisteredDate, RegistrationYear, ValidFrom, ValidTo, IsCurrent)
VALUES (-1, -1, N'Невідомо', 'U', N'Невідомо', N'Невідомо', N'Невідомо',
        '1900-01-01', 1900, '1900-01-01', '9999-12-31', 1);
SET IDENTITY_INSERT dbo.DimCustomer OFF;

SET IDENTITY_INSERT dbo.DimBus ON;
INSERT INTO dbo.DimBus (BusKey, BusID, PlateNumber, Manufacturer, ModelName, BusModel, Capacity,
                        CapacityClass, ManufactureYear, PurchaseDate, Status)
VALUES (-1, -1, N'Невідомо', N'Невідомо', N'Невідомо', N'Невідомо', 0,
        N'Невідомо', 1900, '1900-01-01', N'Unknown');
SET IDENTITY_INSERT dbo.DimBus OFF;

SET IDENTITY_INSERT dbo.DimDriver ON;
INSERT INTO dbo.DimDriver (DriverKey, DriverID, FullName, BirthDate, LicenseCategory, HireDate,
                           HireYear, ExperienceBand, IsActive)
VALUES (-1, -1, N'Невідомо', '1900-01-01', N'D', '1900-01-01', 1900, N'Невідомо', 0);
SET IDENTITY_INSERT dbo.DimDriver OFF;
GO

/* ============================================================================
   ТАБЛИЦІ ФАКТІВ
   ============================================================================ */

/* ---------- FactExcursions: одна екскурсія = один рядок ---------- */
CREATE TABLE dbo.FactExcursions
(
    ExcursionID      INT            NOT NULL,           -- вироджений вимір (бізнес-ключ)
    DateKey          INT            NOT NULL,           -- дата початку
    RouteKey         INT            NOT NULL,
    BusKey           INT            NOT NULL,
    DriverKey        INT            NOT NULL,
    CustomerKey      INT            NOT NULL,
    StatusKey        TINYINT        NOT NULL,
    StartHour        TINYINT        NOT NULL,
    PassengersCount  SMALLINT       NOT NULL,
    SeatsOffered     SMALLINT       NOT NULL,           -- місткість автобуса
    TotalPrice       DECIMAL(12,2)  NOT NULL,
    DurationMinutes  INT            NOT NULL,
    DistanceKm       DECIMAL(7,1)   NOT NULL,
    OccupancyPct     DECIMAL(5,2)   NOT NULL,           -- PassengersCount / SeatsOffered * 100
    AuditID          BIGINT         NULL,               -- пакет, що завантажив рядок
    CONSTRAINT PK_FactExcursions PRIMARY KEY NONCLUSTERED (ExcursionID),
    CONSTRAINT FK_FactExc_Date     FOREIGN KEY (DateKey)     REFERENCES dbo.DimDate (DateKey),
    CONSTRAINT FK_FactExc_Route    FOREIGN KEY (RouteKey)    REFERENCES dbo.DimRoute (RouteKey),
    CONSTRAINT FK_FactExc_Bus      FOREIGN KEY (BusKey)      REFERENCES dbo.DimBus (BusKey),
    CONSTRAINT FK_FactExc_Driver   FOREIGN KEY (DriverKey)   REFERENCES dbo.DimDriver (DriverKey),
    CONSTRAINT FK_FactExc_Customer FOREIGN KEY (CustomerKey) REFERENCES dbo.DimCustomer (CustomerKey),
    CONSTRAINT FK_FactExc_Status   FOREIGN KEY (StatusKey)   REFERENCES dbo.DimExcursionStatus (StatusKey)
);
CREATE CLUSTERED INDEX CIX_FactExcursions_Date ON dbo.FactExcursions (DateKey);
GO

/* ---------- FactInvoices: один рахунок = один рядок ---------- */
CREATE TABLE dbo.FactInvoices
(
    InvoiceID         INT            NOT NULL,
    InvoiceNumber     NVARCHAR(20)   NOT NULL,          -- вироджений вимір
    InvoiceDateKey    INT            NOT NULL,
    DueDateKey        INT            NOT NULL,
    CustomerKey       INT            NOT NULL,
    RouteKey          INT            NOT NULL,
    InvoiceStatusKey  TINYINT        NOT NULL,
    Amount            DECIMAL(12,2)  NOT NULL,
    PaidAmount        DECIMAL(12,2)  NOT NULL,          -- на момент завантаження
    DebtAmount        DECIMAL(12,2)  NOT NULL,          -- Amount - PaidAmount
    AuditID           BIGINT         NULL,
    CONSTRAINT PK_FactInvoices PRIMARY KEY NONCLUSTERED (InvoiceID),
    CONSTRAINT FK_FactInv_InvDate  FOREIGN KEY (InvoiceDateKey)   REFERENCES dbo.DimDate (DateKey),
    CONSTRAINT FK_FactInv_DueDate  FOREIGN KEY (DueDateKey)       REFERENCES dbo.DimDate (DateKey),
    CONSTRAINT FK_FactInv_Customer FOREIGN KEY (CustomerKey)      REFERENCES dbo.DimCustomer (CustomerKey),
    CONSTRAINT FK_FactInv_Route    FOREIGN KEY (RouteKey)         REFERENCES dbo.DimRoute (RouteKey),
    CONSTRAINT FK_FactInv_Status   FOREIGN KEY (InvoiceStatusKey) REFERENCES dbo.DimInvoiceStatus (InvoiceStatusKey)
);
CREATE CLUSTERED INDEX CIX_FactInvoices_Date ON dbo.FactInvoices (InvoiceDateKey);
GO

/* ---------- FactPayments: один платіж = один рядок ---------- */
CREATE TABLE dbo.FactPayments
(
    PaymentID         INT            NOT NULL,
    InvoiceNumber     NVARCHAR(20)   NOT NULL,          -- вироджений вимір
    PaymentDateKey    INT            NOT NULL,
    InvoiceDateKey    INT            NOT NULL,          -- role-playing: друга роль DimDate
    CustomerKey       INT            NOT NULL,
    RouteKey          INT            NOT NULL,
    PaymentMethodKey  TINYINT        NOT NULL,
    Amount            DECIMAL(12,2)  NOT NULL,
    DaysFromInvoice   INT            NOT NULL,          -- затримка оплати
    AuditID           BIGINT         NULL,
    CONSTRAINT PK_FactPayments PRIMARY KEY NONCLUSTERED (PaymentID),
    CONSTRAINT FK_FactPay_PayDate  FOREIGN KEY (PaymentDateKey)   REFERENCES dbo.DimDate (DateKey),
    CONSTRAINT FK_FactPay_InvDate  FOREIGN KEY (InvoiceDateKey)   REFERENCES dbo.DimDate (DateKey),
    CONSTRAINT FK_FactPay_Customer FOREIGN KEY (CustomerKey)      REFERENCES dbo.DimCustomer (CustomerKey),
    CONSTRAINT FK_FactPay_Route    FOREIGN KEY (RouteKey)         REFERENCES dbo.DimRoute (RouteKey),
    CONSTRAINT FK_FactPay_Method   FOREIGN KEY (PaymentMethodKey) REFERENCES dbo.DimPaymentMethod (PaymentMethodKey)
);
CREATE CLUSTERED INDEX CIX_FactPayments_Date ON dbo.FactPayments (PaymentDateKey);
GO

/* ============================================================================
   СЛУЖБОВА СХЕМА etl: аудит, помилкові рядки, водяні знаки
   ============================================================================ */
CREATE TABLE etl.AuditLog
(
    AuditID       BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AuditLog PRIMARY KEY,
    PackageName   NVARCHAR(200)  NOT NULL,
    TargetTable   NVARCHAR(128)  NULL,
    StartTime     DATETIME2(0)   NOT NULL CONSTRAINT DF_AuditLog_Start DEFAULT (SYSDATETIME()),
    EndTime       DATETIME2(0)   NULL,
    Status        NVARCHAR(20)   NOT NULL,              -- Running / Success / Failed
    RowsRead      INT            NULL,
    RowsInserted  INT            NULL,
    RowsUpdated   INT            NULL,
    RowsRejected  INT            NULL,
    Message       NVARCHAR(2000) NULL
);

CREATE TABLE etl.ErrorRows
(
    ErrorID           BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ErrorRows PRIMARY KEY,
    AuditID           BIGINT         NULL,
    SourceTable       NVARCHAR(128)  NOT NULL,
    BusinessKey       NVARCHAR(100)  NULL,
    ErrorType         NVARCHAR(100)  NOT NULL,
    ErrorDescription  NVARCHAR(500)  NULL,
    RowData           NVARCHAR(MAX)  NULL,
    LoggedAt          DATETIME2(0)   NOT NULL CONSTRAINT DF_ErrorRows_At DEFAULT (SYSDATETIME())
);

CREATE TABLE etl.Watermark
(
    TableName     NVARCHAR(128) NOT NULL CONSTRAINT PK_Watermark PRIMARY KEY,
    LastLoadedID  BIGINT        NOT NULL CONSTRAINT DF_Watermark_ID DEFAULT (0),
    LastLoadTime  DATETIME2(0)  NULL
);
INSERT INTO etl.Watermark (TableName, LastLoadedID) VALUES
(N'FactExcursions', 0), (N'FactInvoices', 0), (N'FactPayments', 0);
GO

CREATE OR ALTER PROCEDURE etl.usp_AuditStart
    @PackageName NVARCHAR(200),
    @TargetTable NVARCHAR(128) = NULL,
    @AuditID     BIGINT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO etl.AuditLog (PackageName, TargetTable, Status)
    VALUES (@PackageName, @TargetTable, N'Running');
    SET @AuditID = SCOPE_IDENTITY();
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_AuditEnd
    @AuditID      BIGINT,
    @Status       NVARCHAR(20),
    @RowsRead     INT = NULL,
    @RowsInserted INT = NULL,
    @RowsUpdated  INT = NULL,
    @RowsRejected INT = NULL,
    @Message      NVARCHAR(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE etl.AuditLog
    SET EndTime = SYSDATETIME(), Status = @Status,
        RowsRead = @RowsRead, RowsInserted = @RowsInserted,
        RowsUpdated = @RowsUpdated, RowsRejected = @RowsRejected, Message = @Message
    WHERE AuditID = @AuditID;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_GetWatermark
    @TableName NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT LastLoadedID FROM etl.Watermark WHERE TableName = @TableName;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_SetWatermark
    @TableName    NVARCHAR(128),
    @LastLoadedID BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    MERGE etl.Watermark AS t
    USING (SELECT @TableName AS TableName) AS s ON t.TableName = s.TableName
    WHEN MATCHED THEN UPDATE SET LastLoadedID = @LastLoadedID, LastLoadTime = SYSDATETIME()
    WHEN NOT MATCHED THEN INSERT (TableName, LastLoadedID, LastLoadTime)
                          VALUES (@TableName, @LastLoadedID, SYSDATETIME());
END;
GO

/* ---------- Перевірка ---------- */
SELECT N'DimDate' AS TableName, COUNT(*) AS RowsCount FROM dbo.DimDate
UNION ALL SELECT N'DimExcursionStatus', COUNT(*) FROM dbo.DimExcursionStatus
UNION ALL SELECT N'DimInvoiceStatus',   COUNT(*) FROM dbo.DimInvoiceStatus
UNION ALL SELECT N'DimPaymentMethod',   COUNT(*) FROM dbo.DimPaymentMethod
UNION ALL SELECT N'etl.Watermark',      COUNT(*) FROM etl.Watermark;
GO
