/* ============================================================================
   Аналіз впливу індексу на швидкодію (розділ «Аналіз продуктивності»).
   Запит: виручка за жовтень 2026 по маршрутах. Виконайте скрипт частинами
   (виділяйте блок і Execute), записуйте elapsed time з вкладки Messages.
   ============================================================================ */
USE ExcursionsDB;
SET STATISTICS TIME ON;
SET STATISTICS IO ON;

/* --- 1. З індексом IX_Excursions_Start --- */
DBCC DROPCLEANBUFFERS;
SELECT r.RouteName, SUM(e.TotalPrice) AS Revenue
FROM dbo.Excursions AS e
JOIN dbo.Routes AS r ON r.RouteID = e.RouteID
WHERE e.Status = N'Completed' AND e.StartDateTime >= '2026-10-01' AND e.StartDateTime < '2026-11-01'
GROUP BY r.RouteName
ORDER BY Revenue DESC;

/* --- 2. Без індексу (вимикаємо) --- */
ALTER INDEX IX_Excursions_Start ON dbo.Excursions DISABLE;
DBCC DROPCLEANBUFFERS;
SELECT r.RouteName, SUM(e.TotalPrice) AS Revenue
FROM dbo.Excursions AS e
JOIN dbo.Routes AS r ON r.RouteID = e.RouteID
WHERE e.Status = N'Completed' AND e.StartDateTime >= '2026-10-01' AND e.StartDateTime < '2026-11-01'
GROUP BY r.RouteName
ORDER BY Revenue DESC;

/* --- 3. ОБОВ’ЯЗКОВО: повернути індекс --- */
ALTER INDEX IX_Excursions_Start ON dbo.Excursions REBUILD;

SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
