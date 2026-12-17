-- ============================================================
-- RESTAURANTE LAS CAMELIAS
-- 06. Respaldo y restauración (lo que hace el panel del administrador)
-- ------------------------------------------------------------
-- Se ejecuta como administrador y SIEMPRE desde master:
-- no se puede restaurar una base mientras estás conectado a ella.
--
-- Si no se pone carpeta, el .bak se guarda en la carpeta de respaldos
-- de la instancia (por ejemplo C:\Program Files\Microsoft SQL Server\
-- MSSQL16.MSSQLSERVER\MSSQL\Backup). Así se evitan errores de permisos
-- de Windows sobre otras carpetas.
-- ============================================================

USE master;
GO

-- ------------------------------------------------------------
-- RESPALDAR
-- ------------------------------------------------------------
BACKUP DATABASE RestauranteLasCamelias
TO DISK = 'RestauranteLasCamelias_prueba.bak'
WITH INIT;          -- INIT: si el archivo ya existe, lo reemplaza
GO

-- ------------------------------------------------------------
-- RESTAURAR
-- 1. Sacar a todos los usuarios conectados (SINGLE_USER)
-- 2. Restaurar encima de la base actual (REPLACE)
-- 3. Dejar que todos vuelvan a entrar (MULTI_USER)
-- ------------------------------------------------------------
ALTER DATABASE RestauranteLasCamelias SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
GO

RESTORE DATABASE RestauranteLasCamelias
FROM DISK = 'RestauranteLasCamelias_prueba.bak'
WITH REPLACE;
GO

ALTER DATABASE RestauranteLasCamelias SET MULTI_USER;
GO

-- Los LOGINS viven en master, así que siguen funcionando después de restaurar:
-- los USERS restaurados se vuelven a ligar solos con su LOGIN del mismo servidor.
