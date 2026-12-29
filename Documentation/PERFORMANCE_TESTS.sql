/* ============================================================================
   Аналіз продуктивності (розділ «Аналіз продуктивності» методички)
   1. Вплив індексів на простий аналітичний запит
   2. Оптимізація найповільнішого запиту (columnstore-індекс)
   Для кожного запиту зверніть увагу у вкладці Messages на:
       logical reads            — кількість прочитаних сторінок
       elapsed time             — загальний час, мс
   Запускайте блоки ПО ОДНОМУ (виділіть блок і натисніть Execute).
   ============================================================================ */
USE ExcursionsDB;
GO
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

/* ------------------------------------------------------------------
   ЧАСТИНА 1. Вплив індексів
   Запит Q1: виручка виконаних екскурсій 2024 року за категоріями.
   ------------------------------------------------------------------ */

/* 1.1  З індексами (стан за замовчуванням) */
DBCC DROPCLEANBUFFERS;
SELECT rc.CategoryName, SUM(e.TotalPrice) AS Revenue
FROM dbo.Excursions AS e
JOIN dbo.Routes AS r ON r.RouteID = e.RouteID
JOIN dbo.RouteCategories AS rc ON rc.CategoryID = r.CategoryID
WHERE e.Status = N'Completed'
  AND e.StartDateTime >= '2024-01-01' AND e.StartDateTime < '2025-01-01'
GROUP BY rc.CategoryName
ORDER BY Revenue DESC;
GO

/* 1.2  Вимикаємо обидва індекси, що містять StartDateTime і TotalPrice */
ALTER INDEX IX_Excursions_Start       ON dbo.Excursions DISABLE;
ALTER INDEX IX_Excursions_Route_Start ON dbo.Excursions DISABLE;
GO

/* 1.3  Той самий запит без індексів (повне читання таблиці) */
DBCC DROPCLEANBUFFERS;
SELECT rc.CategoryName, SUM(e.TotalPrice) AS Revenue
FROM dbo.Excursions AS e
JOIN dbo.Routes AS r ON r.RouteID = e.RouteID
JOIN dbo.RouteCategories AS rc ON rc.CategoryID = r.CategoryID
WHERE e.Status = N'Completed'
  AND e.StartDateTime >= '2024-01-01' AND e.StartDateTime < '2025-01-01'
GROUP BY rc.CategoryName
ORDER BY Revenue DESC;
GO

/* 1.4  ОБОВ'ЯЗКОВО повертаємо індекси */
ALTER INDEX IX_Excursions_Start       ON dbo.Excursions REBUILD;
ALTER INDEX IX_Excursions_Route_Start ON dbo.Excursions REBUILD;
GO

/* ------------------------------------------------------------------
   ЧАСТИНА 2. Оптимізація найповільнішого запиту
   Запит Q2: виручка й унікальні клієнти за маршрутом і місяцем.
   ------------------------------------------------------------------ */

/* 2.1  До оптимізації */
DBCC DROPCLEANBUFFERS;
SELECT r.RouteName, YEAR(e.StartDateTime) AS Y, MONTH(e.StartDateTime) AS M,
       SUM(CASE WHEN e.Status = N'Completed' THEN e.TotalPrice ELSE 0 END) AS Revenue,
       COUNT(DISTINCT e.CustomerID) AS UniqueCustomers
FROM dbo.Excursions AS e
JOIN dbo.Routes AS r ON r.RouteID = e.RouteID
GROUP BY r.RouteName, YEAR(e.StartDateTime), MONTH(e.StartDateTime);
GO

/* 2.2  Створюємо стовпцевий (columnstore) індекс для аналітики */
CREATE NONCLUSTERED COLUMNSTORE INDEX NCCI_Excursions_Analytics
ON dbo.Excursions (RouteID, CustomerID, StartDateTime, Status, TotalPrice, PassengersCount);
GO

/* 2.3  Той самий запит після оптимізації */
DBCC DROPCLEANBUFFERS;
SELECT r.RouteName, YEAR(e.StartDateTime) AS Y, MONTH(e.StartDateTime) AS M,
       SUM(CASE WHEN e.Status = N'Completed' THEN e.TotalPrice ELSE 0 END) AS Revenue,
       COUNT(DISTINCT e.CustomerID) AS UniqueCustomers
FROM dbo.Excursions AS e
JOIN dbo.Routes AS r ON r.RouteID = e.RouteID
GROUP BY r.RouteName, YEAR(e.StartDateTime), MONTH(e.StartDateTime);
GO

/* 2.4  Прибираємо тестовий індекс (columnstore сповільнює масову вставку в OLTP) */
DROP INDEX NCCI_Excursions_Analytics ON dbo.Excursions;
GO

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

/* ------------------------------------------------------------------
   Розмір таблиць та індексів — для розділу про масштабування
   ------------------------------------------------------------------ */
SELECT t.name AS TableName,
       SUM(CASE WHEN i.index_id IN (0,1) THEN ps.row_count ELSE 0 END) AS Rows,
       CAST(SUM(ps.reserved_page_count) * 8 / 1024.0 AS DECIMAL(10,1)) AS ReservedMB
FROM sys.dm_db_partition_stats AS ps
JOIN sys.tables  AS t ON t.object_id = ps.object_id
JOIN sys.indexes AS i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
GROUP BY t.name
ORDER BY ReservedMB DESC;
GO
