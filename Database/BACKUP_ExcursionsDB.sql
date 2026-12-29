/* ============================================================================
   Резервна копія згенерованої бази (етап 2.3 методички).
   Копія зберігається в стандартну папку бекапів вашого екземпляра SQL Server.
   Відновлення: RESTORE DATABASE ExcursionsDB FROM DISK = N'<шлях з PRINT>' WITH REPLACE;
   ============================================================================ */
USE master;
GO
DECLARE @dir NVARCHAR(400) = CAST(SERVERPROPERTY('InstanceDefaultBackupPath') AS NVARCHAR(400));
DECLARE @file NVARCHAR(500) = CONCAT(@dir, IIF(RIGHT(@dir, 1) = N'\', N'', N'\'), N'ExcursionsDB_full.bak');

BACKUP DATABASE ExcursionsDB
    TO DISK = @file
    WITH INIT, COMPRESSION, CHECKSUM, STATS = 10,
         NAME = N'ExcursionsDB full backup after data generation';

PRINT N'Резервну копію збережено: ' + @file;
GO
