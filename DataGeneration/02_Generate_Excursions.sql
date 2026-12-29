/* ============================================================================
   Генерація даних 2/3: екскурсії (таблиця фактів), ~600 000 рядків
   Період: 2021-11-01 ... 2026-10-31 (1826 днів = 5 років)

   Реалістичність:
     * сезонність (літо — пік, листопад–лютий — спад);
     * вихідні завантаженіші за будні;
     * щорічне зростання попиту (~5%) та інфляція цін (~7% на рік);
     * популярність маршрутів і активність замовників розподілені нерівномірно
       (ступенева функція) — деякі маршрути та клієнти значно популярніші;
     * ~6% екскурсій скасовано.

   Гарантія відсутності перетинів у часі:
     у кожен день кожен автобус і кожен шофер виконує НЕ БІЛЬШЕ ОДНІЄЇ екскурсії
     (автобус = (номер_запису + зсув_дня) mod К-сть_автобусів,
      шофер  = (номер_запису * 7 + зсув_дня) mod К-сть_шоферів; 7 і 2000 взаємно прості).
   Тому тригери перетину (CREATE_TRIGGERS.sql) не будуть порушені.
   ============================================================================ */
USE ExcursionsDB;
SET NOCOUNT ON;

IF EXISTS (SELECT 1 FROM dbo.Excursions)
BEGIN
    RAISERROR(N'Таблиця Excursions вже містить дані. Скрипт слід запускати на порожній таблиці.', 16, 1);
    RETURN;
END;

/* ---------- Параметри ---------- */
DECLARE @StartDate  DATE         = '2021-11-01';
DECLARE @Days       INT          = 1826;
DECLARE @BaseDaily  DECIMAL(8,2) = 275;      -- базова кількість екскурсій на день (налаштовує загальний обсяг)
DECLARE @BusCount   INT          = (SELECT COUNT(*) FROM dbo.Buses);
DECLARE @DrvCount   INT          = (SELECT COUNT(*) FROM dbo.Drivers);
DECLARE @RouteCount INT          = (SELECT COUNT(*) FROM dbo.Routes);
DECLARE @CustCount  INT          = (SELECT COUNT(*) FROM dbo.Customers);
DECLARE @MaxPerDay  INT          = @BusCount - 30;   -- резерв 30 автобусів на ремонт/простій

IF OBJECT_ID('tempdb..#Nums') IS NOT NULL DROP TABLE #Nums;
SELECT TOP (200000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
INTO #Nums
FROM sys.all_columns AS a CROSS JOIN sys.all_columns AS b;
CREATE UNIQUE CLUSTERED INDEX IX_Nums ON #Nums (n);

/* ---------- 1. План по днях: скільки екскурсій у кожен день ---------- */
IF OBJECT_ID('tempdb..#DayRaw')  IS NOT NULL DROP TABLE #DayRaw;
IF OBJECT_ID('tempdb..#DayPlan') IS NOT NULL DROP TABLE #DayPlan;

SELECT  n - 1                                   AS DayNo,
        DATEADD(DAY, n - 1, @StartDate)         AS DayDate,
        CAST(ROUND(
              @BaseDaily
            * CHOOSE(MONTH(DATEADD(DAY, n - 1, @StartDate)),
                     0.60, 0.65, 0.80, 1.00, 1.30, 1.50, 1.60, 1.60, 1.20, 0.90, 0.65, 0.70)     -- сезонність
            * CASE WHEN (DATEDIFF(DAY, '19000101', DATEADD(DAY, n - 1, @StartDate)) % 7) >= 5
                   THEN 1.25 ELSE 1.00 END                                                        -- вихідні (1900-01-01 = пн)
            * (1.0 + 0.05 * ((n - 1) / 365.0))                                                    -- зростання попиту
            * (0.90 + (CHECKSUM(NEWID()) & 2147483647) % 21 / 100.0)                              -- випадковий шум +-10%
        , 0) AS INT)                            AS RawCnt,
        (CHECKSUM(NEWID()) & 2147483647) % @BusCount AS BusOff,
        (CHECKSUM(NEWID()) & 2147483647) % @DrvCount AS DrvOff
INTO #DayRaw
FROM #Nums
WHERE n <= @Days;

SELECT  DayNo, DayDate,
        CASE WHEN RawCnt > @MaxPerDay THEN @MaxPerDay ELSE RawCnt END AS Cnt,
        BusOff, DrvOff
INTO #DayPlan
FROM #DayRaw;

/* ---------- 2. Проміжна таблиця: по рядку на кожну майбутню екскурсію ---------- */
IF OBJECT_ID('tempdb..#Stage') IS NOT NULL DROP TABLE #Stage;

SELECT  p.DayNo,
        p.DayDate,
        ((nm.n - 1 + p.BusOff) % @BusCount) + 1            AS BusID,
        (((nm.n - 1) * 7 + p.DrvOff) % @DrvCount) + 1      AS DriverID,
        CHECKSUM(NEWID()) & 2147483647 AS r1,   -- маршрут
        CHECKSUM(NEWID()) & 2147483647 AS r2,   -- статус
        CHECKSUM(NEWID()) & 2147483647 AS r3,   -- час початку
        CHECKSUM(NEWID()) & 2147483647 AS r4,   -- заповненість
        CHECKSUM(NEWID()) & 2147483647 AS r5,   -- відхилення тривалості
        CHECKSUM(NEWID()) & 2147483647 AS r6,   -- знижка/надбавка
        CHECKSUM(NEWID()) & 2147483647 AS r7    -- замовник
INTO #Stage
FROM #DayPlan AS p
JOIN #Nums    AS nm ON nm.n <= p.Cnt;

PRINT N'Заплановано екскурсій: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

/* ---------- 3. Вставка в Excursions (в хронологічному порядку) ---------- */
INSERT INTO dbo.Excursions
    (RouteID, BusID, DriverID, CustomerID, StartDateTime, EndDateTime,
     PassengersCount, TotalPrice, Status)
SELECT  rt.RouteID,
        s.BusID,
        s.DriverID,
        cs.CustomerID,
        st.StartDT,
        DATEADD(MINUTE, CAST(rt.DurationHours * 60 AS INT) + (s.r5 % 61) - 30, st.StartDT),
        px.Pax,
        CAST(ROUND(px.Pax * rt.BasePricePerPerson
                   * (1.0 + 0.07 * (s.DayNo / 365))            -- інфляція: +7% щороку
                   * (0.95 + (s.r6 % 11) / 100.0), 2) AS DECIMAL(12,2)),
        CASE WHEN s.r2 % 100 < 6 THEN N'Cancelled' ELSE N'Completed' END
FROM #Stage AS s
-- нерівномірний вибір маршруту: 1 + floor(N * x^1.6), x in [0,1)
CROSS APPLY (SELECT 1 + CAST(@RouteCount * POWER(CAST(s.r1 % 1000000 AS FLOAT) / 1000000.0, 1.6) AS INT) AS RouteID) AS rs
JOIN dbo.Routes     AS rt ON rt.RouteID = rs.RouteID
JOIN dbo.Buses      AS b  ON b.BusID = s.BusID
JOIN dbo.BusModels  AS m  ON m.BusModelID = b.BusModelID
-- нерівномірний вибір замовника: частина клієнтів повертається значно частіше
CROSS APPLY (SELECT 1 + CAST(@CustCount * POWER(CAST(s.r7 % 1000000 AS FLOAT) / 1000000.0, 1.4) AS INT) AS CustomerID) AS cs
-- вечірні маршрути (категорія 8) починаються о 17:00–18:30, решта — з 06:00 до 11:00
CROSS APPLY (SELECT DATEADD(MINUTE,
                            CASE WHEN rt.CategoryID = 8 THEN 1020 + 30 * (s.r3 % 4)
                                 ELSE 360 + 30 * (s.r3 % 11) END,
                            CAST(s.DayDate AS DATETIME2(0))) AS StartDT) AS st
-- заповненість автобуса 45–100% місткості (завжди <= Capacity)
CROSS APPLY (SELECT CAST(m.Capacity * (0.45 + 0.55 * (s.r4 % 1000) / 1000.0) AS INT) AS Pax) AS px
ORDER BY st.StartDT, s.BusID;

/* ---------- 4. Дата реєстрації замовника: не пізніше першої його екскурсії ---------- */
UPDATE c
SET    c.RegisteredDate = DATEADD(DAY, -(c.CustomerID % 45), x.FirstDate)
FROM   dbo.Customers AS c
JOIN  (SELECT CustomerID, CAST(MIN(StartDateTime) AS DATE) AS FirstDate
       FROM dbo.Excursions
       GROUP BY CustomerID) AS x
  ON   x.CustomerID = c.CustomerID;

/* ---------- Підсумок ---------- */
SELECT  COUNT(*)                                         AS ExcursionsTotal,
        SUM(CASE WHEN Status = N'Completed' THEN 1 END)  AS Completed,
        SUM(CASE WHEN Status = N'Cancelled' THEN 1 END)  AS Cancelled,
        MIN(StartDateTime)                               AS FirstExcursion,
        MAX(StartDateTime)                               AS LastExcursion
FROM dbo.Excursions;
