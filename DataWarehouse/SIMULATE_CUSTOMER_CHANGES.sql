/* ============================================================================
   Імітація змін у джерелі для демонстрації SCD Type 2.
   Скрипт ПОМІНЯЄ МІСТО (Львів <-> Київ) у замовників з ID 1001–1100,
   які зараз у Львові або Києві. Запустіть його, потім ETL-пакет, потім
   перевірочний запит. Повторний запуск повертає міста назад.
   Тестуйте не частіше одного разу на день (ключ версії: CustomerID + ValidFrom).
   ============================================================================ */
USE ExcursionsDB;
GO

UPDATE dbo.Customers
SET    CityID = CASE CityID WHEN 1 THEN 2 ELSE 1 END     -- 1 = Львів, 2 = Київ
WHERE  CustomerID BETWEEN 1001 AND 1100
  AND  CityID IN (1, 2);

SELECT @@ROWCOUNT AS ChangedCustomers;
GO

/* ---------- Перевірка історії у сховищі (після запуску ETL) ---------- */
/*
USE ExcursionsDW;
SELECT CustomerID, CustomerName, CityName, Region, ValidFrom, ValidTo, IsCurrent
FROM dbo.DimCustomer
WHERE CustomerID IN (SELECT CustomerID FROM dbo.DimCustomer GROUP BY CustomerID HAVING COUNT(*) > 1)
ORDER BY CustomerID, ValidFrom;
*/
