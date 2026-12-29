/* ============================================================================
   Проміжна таблиця для FactInvoices: сума платежів по кожному рахунку.
   Її заповнює SSIS-потік з компонентом Aggregate (Group by InvoiceID, Sum, Count),
   а потім із неї береться PaidAmount для FactInvoices.
   ============================================================================ */
USE ExcursionsDW;
GO

IF OBJECT_ID(N'etl.StgInvoicePaid') IS NULL
    CREATE TABLE etl.StgInvoicePaid
    (
        InvoiceID      INT            NOT NULL CONSTRAINT PK_StgInvoicePaid PRIMARY KEY,
        PaidAmount     DECIMAL(38,2)  NOT NULL,
        PaymentsCount  INT            NOT NULL
    );
GO

SELECT N'etl.StgInvoicePaid створено' AS Result, COUNT(*) AS RowsCount FROM etl.StgInvoicePaid;
GO
