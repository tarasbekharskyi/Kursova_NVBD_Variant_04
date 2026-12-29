/* ============================================================================
   Курсова робота: Надвеликі бази даних
   Варіант 4: «Екскурсії»
   Файл 1/6: створення бази даних ExcursionsDB (OLTP-джерело для DW)
   Порядок запуску всіх скриптів описано в README.md
   ============================================================================ */
USE master;
GO

/* Якщо потрібно почати з нуля — розкоментуйте блок нижче (ВИДАЛИТЬ усі дані!)
IF DB_ID(N'ExcursionsDB') IS NOT NULL
BEGIN
    ALTER DATABASE ExcursionsDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE ExcursionsDB;
END
GO
*/

IF DB_ID(N'ExcursionsDB') IS NULL
    CREATE DATABASE ExcursionsDB COLLATE Ukrainian_CI_AS;   -- правильне сортування кирилиці
GO

/* Проста модель відновлення пришвидшує масове завантаження даних */
ALTER DATABASE ExcursionsDB SET RECOVERY SIMPLE;
GO

/* Заздалегідь збільшуємо файли, щоб уникнути безлічі автозбільшень під час генерації */
ALTER DATABASE ExcursionsDB MODIFY FILE (NAME = N'ExcursionsDB',     SIZE = 1024MB, FILEGROWTH = 256MB);
ALTER DATABASE ExcursionsDB MODIFY FILE (NAME = N'ExcursionsDB_log', SIZE = 512MB,  FILEGROWTH = 128MB);
GO

PRINT N'База даних ExcursionsDB готова.';
GO
