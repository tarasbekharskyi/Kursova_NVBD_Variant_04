/* ============================================================================
   Контроль якості ETL: перевірка кількості рядків між джерелом і сховищем.
   etl.DqCheckList  — перелік таблиць, які перевіряє цикл For Each Loop.
   etl.DqRowCounts  — результати перевірок (по рядку на кожну таблицю й запуск).
   ============================================================================ */
USE ExcursionsDW;
GO

IF OBJECT_ID(N'etl.DqCheckList') IS NULL
BEGIN
    CREATE TABLE etl.DqCheckList
    (
        TableName    NVARCHAR(128) NOT NULL CONSTRAINT PK_DqCheckList PRIMARY KEY,   -- таблиця у сховищі
        SourceTable  NVARCHAR(128) NOT NULL                                           -- відповідна таблиця в ExcursionsDB
    );

    INSERT INTO etl.DqCheckList (TableName, SourceTable) VALUES
    (N'FactExcursions', N'Excursions'),
    (N'FactInvoices',   N'Invoices'),
    (N'FactPayments',   N'Payments');
END;
GO

IF OBJECT_ID(N'etl.DqRowCounts') IS NULL
    CREATE TABLE etl.DqRowCounts
    (
        CheckID     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_DqRowCounts PRIMARY KEY,
        AuditID     BIGINT        NULL,
        TableName   NVARCHAR(128) NOT NULL,
        SourceRows  BIGINT        NOT NULL,
        DwRows      BIGINT        NOT NULL,
        IsMatch     AS (CASE WHEN SourceRows = DwRows THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END),
        CheckTime   DATETIME2(0)  NOT NULL CONSTRAINT DF_DqRowCounts_Time DEFAULT (SYSDATETIME())
    );
GO

SELECT TableName, SourceTable FROM etl.DqCheckList ORDER BY TableName;
GO
