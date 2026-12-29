/* ============================================================================
   Проміжна таблиця для SCD Type 2 виміру DimCustomer.
   SSIS записує сюди замовників, у яких змінилися відстежувані атрибути
   (місто, область). Потім Execute SQL Task закриває стару версію й додає нову.
   ============================================================================ */
USE ExcursionsDW;
GO

IF OBJECT_ID(N'etl.StgCustomerChanged') IS NULL
    CREATE TABLE etl.StgCustomerChanged
    (
        CustomerID        INT            NOT NULL,
        CustomerName      NVARCHAR(200)  NOT NULL,
        CustomerType      CHAR(1)        NOT NULL,
        CustomerTypeName  NVARCHAR(30)   NOT NULL,
        CityName          NVARCHAR(100)  NOT NULL,
        Region            NVARCHAR(100)  NOT NULL,
        RegisteredDate    DATE           NOT NULL,
        RegistrationYear  SMALLINT       NOT NULL,
        OldCustomerKey    INT            NOT NULL      -- CustomerKey версії, яку треба закрити
    );
GO

SELECT N'etl.StgCustomerChanged створено' AS Result, COUNT(*) AS RowsCount FROM etl.StgCustomerChanged;
GO
