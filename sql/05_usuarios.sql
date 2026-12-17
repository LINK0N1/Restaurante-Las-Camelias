-- ============================================================
-- RESTAURANTE LAS CAMELIAS
-- 05. Usuarios: LOGIN (servidor) -> USER (base) -> GRANT (permisos)
-- ------------------------------------------------------------
-- Mismo proceso que el ejemplo de la maestra (UsuarioEscuela):
--   1. CREATE LOGIN  a nivel servidor (para poder conectarse)
--   2. CREATE USER   dentro de RestauranteLasCamelias (para poder entrar a la base)
--   3. GRANT         solo los permisos que necesita cada rol
--
-- ANTES DE CORRERLO: el servidor tiene que estar en modo mixto
-- (SQL Server and Windows Authentication mode) y reiniciado.
-- Si la consulta de abajo regresa 1, todavía NO está en modo mixto
-- y ningún login de este script va a poder conectarse.
--
-- Contraseña de prueba de todos: Camelias2026*
-- (cámbienlas antes de usarlo en serio; el administrador puede hacerlo desde la app)
-- ============================================================

USE master;
GO

-- 0 = modo mixto (bien)   1 = solo Windows (hay que cambiarlo)
SELECT SERVERPROPERTY('IsIntegratedSecurityOnly') AS ModoAutenticacion;
GO

-- ------------------------------------------------------------
-- 1. LOGINS (nivel servidor)
-- ------------------------------------------------------------
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'admin')
    CREATE LOGIN admin
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'gerente')
    CREATE LOGIN gerente
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'leo')
    CREATE LOGIN leo
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'amaury')
    CREATE LOGIN amaury
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'gigi')
    CREATE LOGIN gigi
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'lupita')
    CREATE LOGIN lupita
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'lionel')
    CREATE LOGIN lionel
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'ana')
    CREATE LOGIN ana
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'carlos')
    CREATE LOGIN carlos
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = 'sofia')
    CREATE LOGIN sofia
    WITH PASSWORD = 'Camelias2026*',
         DEFAULT_DATABASE = RestauranteLasCamelias,
         CHECK_POLICY = ON,
         CHECK_EXPIRATION = OFF;
GO

-- Por si alguno estaba deshabilitado de una prueba anterior
ALTER LOGIN admin ENABLE;
ALTER LOGIN gerente ENABLE;
ALTER LOGIN leo ENABLE;
ALTER LOGIN amaury ENABLE;
ALTER LOGIN gigi ENABLE;
ALTER LOGIN lupita ENABLE;
ALTER LOGIN lionel ENABLE;
ALTER LOGIN ana ENABLE;
ALTER LOGIN carlos ENABLE;
ALTER LOGIN sofia ENABLE;
GO

-- El administrador puede crear logins, usuarios y respaldar/restaurar bases:
-- se agrega al rol de servidor sysadmin. Dentro de cualquier base entra como dbo,
-- por eso no necesita CREATE USER ni GRANT.
ALTER SERVER ROLE sysadmin ADD MEMBER admin;
GO

-- ------------------------------------------------------------
-- 2. USERS dentro de la base (uno por login, con el mismo nombre)
-- ------------------------------------------------------------
USE RestauranteLasCamelias;
GO

IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'gerente')
    CREATE USER gerente FOR LOGIN gerente;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'leo')
    CREATE USER leo FOR LOGIN leo;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'amaury')
    CREATE USER amaury FOR LOGIN amaury;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'gigi')
    CREATE USER gigi FOR LOGIN gigi;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'lupita')
    CREATE USER lupita FOR LOGIN lupita;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'lionel')
    CREATE USER lionel FOR LOGIN lionel;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'ana')
    CREATE USER ana FOR LOGIN ana;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'carlos')
    CREATE USER carlos FOR LOGIN carlos;
GO
IF NOT EXISTS (SELECT * FROM sys.database_principals WHERE name = 'sofia')
    CREATE USER sofia FOR LOGIN sofia;
GO

-- ------------------------------------------------------------
-- 3. PERMISOS (GRANT)
-- ------------------------------------------------------------

-- GERENTE: administra personal y menú, ve reportes y hace el corte de caja.
-- No puede crear usuarios, restaurar ni modificar cuentas cobradas.
GRANT SELECT, INSERT, UPDATE ON SCHEMA::personal TO gerente;
GRANT SELECT, INSERT, UPDATE ON SCHEMA::menu TO gerente;
GRANT EXECUTE ON SCHEMA::personal TO gerente;
GRANT EXECUTE ON SCHEMA::menu TO gerente;
GRANT SELECT ON SCHEMA::pedidos TO gerente;
GRANT SELECT ON SCHEMA::reservaciones TO gerente;
GRANT EXECUTE ON pedidos.sp_corte_caja TO gerente;
GRANT EXECUTE ON seguridad.sp_mi_usuario TO gerente;
GO

-- MESEROS: solo ejecutan los procedimientos de su trabajo (mesas, órdenes, cobro e historial de recibos)
-- y leen el menú aprobado. No pueden leer ni escribir tablas directamente.
GRANT EXECUTE ON seguridad.sp_mi_usuario TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_mesas_mesero TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON reservaciones.sp_reservaciones_hoy TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_abrir_mesa TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_orden_de_mesa TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_agregar_platillo TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_quitar_platillo TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_detalle_orden TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_cancelar_orden TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_cobrar TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_solicitar_factura TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_mis_cobros TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON pedidos.sp_clientes_registrados TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON personal.sp_solicitar_permiso TO leo, amaury, gigi, lupita, lionel;
GRANT EXECUTE ON personal.sp_mis_permisos TO leo, amaury, gigi, lupita, lionel;
GRANT SELECT ON menu.vw_menu_aprobado TO leo, amaury, gigi, lupita, lionel;
GO

-- CLIENTES: ven el menú, reservan, se sientan en una mesa, reciben la notificación de su recibo,
-- consultan su historial de pagos, piden factura y actualizan sus datos.
-- Pueden sentarse en una mesa libre (abrir mesa) y ver su mesa,
-- pero NO ordenan y NO pagan: eso lo hace el mesero.
GRANT EXECUTE ON seguridad.sp_mi_usuario TO ana, carlos, sofia;
GRANT EXECUTE ON pedidos.sp_mesas_libres TO ana, carlos, sofia;
GRANT EXECUTE ON pedidos.sp_abrir_mesa TO ana, carlos, sofia;
GRANT EXECUTE ON pedidos.sp_mi_orden TO ana, carlos, sofia;
GRANT EXECUTE ON pedidos.sp_detalle_orden TO ana, carlos, sofia;
GRANT EXECUTE ON pedidos.sp_solicitar_factura TO ana, carlos, sofia;
GRANT EXECUTE ON pedidos.sp_mis_consumos TO ana, carlos, sofia;
GRANT EXECUTE ON pedidos.sp_recibos_nuevos TO ana, carlos, sofia;
GRANT EXECUTE ON reservaciones.sp_crear_reservacion TO ana, carlos, sofia;
GRANT EXECUTE ON reservaciones.sp_cancelar_reservacion TO ana, carlos, sofia;
GRANT EXECUTE ON reservaciones.sp_mis_reservaciones TO ana, carlos, sofia;
GRANT EXECUTE ON reservaciones.sp_mis_datos TO ana, carlos, sofia;
GRANT EXECUTE ON reservaciones.sp_actualizar_mis_datos TO ana, carlos, sofia;
GRANT SELECT ON menu.vw_menu_aprobado TO ana, carlos, sofia;
GO

-- ------------------------------------------------------------
-- 4. VERIFICAR los permisos de cada usuario (como en el ejemplo de la maestra)
-- ------------------------------------------------------------
SELECT USER_NAME(grantee_principal_id) AS Usuario,
       permission_name AS Permiso,
       state_desc AS Estado
FROM sys.database_permissions
WHERE grantee_principal_id IN (USER_ID('gerente'), USER_ID('leo'), USER_ID('ana'))
ORDER BY Usuario;
GO

-- Logins creados y si están habilitados (is_disabled = 0)
SELECT name, is_disabled, default_database_name
FROM sys.server_principals
WHERE name IN ('admin', 'gerente', 'leo', 'amaury', 'gigi', 'lupita', 'lionel', 'ana', 'carlos', 'sofia');
GO
