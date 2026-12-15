-- ============================================================
-- RESTAURANTE TONTOTIUH
-- 07. Consultas de revision (para comprobar todo lo que se registre)
-- ------------------------------------------------------------
-- PARA QUE SIRVE
--   Ver y comprobar lo que se va registrando en la base (lo que hacen
--   los demas desde la app) con consultas, subconsultas, inserts y
--   procedimientos almacenados.
--
-- COMO USARLO
--   1. Abrelo en SSMS (Windows Authentication, igual que los scripts 01 a 05).
--   2. NO lo ejecutes completo. Selecciona un bloque (o una sola consulta)
--      y presiona F5: SSMS ejecuta solo lo seleccionado.
--   3. Orden recomendado la primera vez:  0, 1, 2, 3 y 4.
--
-- QUE SECCIONES SOLO LEEN Y CUALES MODIFICAN DATOS
--   Solo leen:  0, 2, 3, 4, 5, 6, 7, 8, 12 y 13
--   Crean cosas:  1 (3 procedimientos de revision en dbo)
--   Modifican datos (de prueba):  9, 10, 11 y 14
--
-- CONECTAR COMO OTRO USUARIO O DESDE OTRA COMPUTADORA
--   En SSMS: clic derecho dentro de esta ventana > Connection > Change Connection
--     Server name:     localhost   (o la IP del servidor, ej. 192.168.1.77)
--     Authentication:  SQL Server Authentication
--     Login:           leo, ana, gerente...   Password: Tontotiuh2026*
--   Despues ejecuta la seccion 0 para quedar dentro de la base.
--
-- DISFRAZARSE DE OTRO USUARIO SIN RECONECTAR
--   EXECUTE AS USER = 'leo';   -- a partir de aqui eres el mesero leo
--   ...
--   REVERT;                    -- vuelves a ser administrador
--   Si de pronto todo te dice "permission denied", ejecuta REVERT;
-- ============================================================


-- ============================================================
-- 0. CONECTAR A LA BASE (ejecuta esto primero)
-- ============================================================
USE RestauranteTontotiuh;
GO

-- Si quedaste disfrazado de otro usuario por un error, esto te regresa a administrador
REVERT;
GO

-- Con quien estoy conectado y a que base
SELECT DB_NAME()                        AS base_actual,
       @@SERVERNAME                     AS servidor,
       SUSER_SNAME()                    AS login_actual,
       USER_NAME()                      AS usuario_en_la_base,
       HOST_NAME()                      AS esta_computadora,
       SERVERPROPERTY('ProductVersion') AS version_sql;
GO

-- Las tablas de la base (deben ser 18)
SELECT S.name AS esquema, T.name AS tabla
FROM sys.tables AS T
     INNER JOIN sys.schemas AS S ON S.schema_id = T.schema_id
ORDER BY S.name, T.name;
GO

-- Comprueba que la base es la version nueva
SELECT CASE WHEN OBJECT_ID('pedidos.contiene', 'U') IS NOT NULL
            THEN 'OK: la base es la version nueva (existe pedidos.contiene)'
            ELSE 'ATENCION: falta pedidos.contiene. Vuelve a correr los scripts 01 a 05'
       END AS revision;
GO


-- ============================================================
-- 1. PROCEDIMIENTOS DE REVISION (ejecutalos UNA vez)
--    Se crean en dbo. Si vuelves a correr 01_base_y_tablas.sql
--    se borran con la base y hay que crearlos otra vez.
-- ============================================================

-- 1.1 Todo lo que se ha registrado, lo mas nuevo primero.
--     @p_horas: NULL = todo | 1 = ultima hora | 24 = ultimo dia
CREATE OR ALTER PROCEDURE dbo.sp_rev_actividad
    @p_horas INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT fecha, tipo, detalle
    FROM (
        SELECT O.fecha AS fecha,
               'Orden abierta' AS tipo,
               'Orden #' + CAST(O.id_orden AS VARCHAR(10))
               + ' - mesa ' + CAST(M.numero_mesa AS VARCHAR(10))
               + ' - ' + CAST(O.num_personas AS VARCHAR(10)) + ' personas'
               + ' - atiende ' + ME.nombre AS detalle
        FROM pedidos.orden AS O
             INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
             INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero

        UNION ALL
        SELECT V.fecha,
               'Cuenta cobrada',
               V.folio + ' - mesa ' + CAST(M.numero_mesa AS VARCHAR(10))
               + ' - total $' + CAST(V.total AS VARCHAR(20))
        FROM pedidos.vw_cuentas AS V
             INNER JOIN pedidos.orden AS O ON O.id_orden = V.id_orden
             INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa

        UNION ALL
        SELECT F.fecha,
               'Factura',
               'F-' + CAST(F.id_cuenta AS VARCHAR(10)) + ' - uso CFDI ' + F.uso_cfdi
        FROM pedidos.factura AS F

        UNION ALL
        SELECT R.creada,
               'Reservacion',
               C.nombre + ' ' + C.apellido + ' - '
               + CAST(R.num_personas AS VARCHAR(10)) + ' personas el '
               + CONVERT(VARCHAR(16), R.fecha_hora, 120) + ' (' + R.estado + ')'
        FROM reservaciones.vw_reservaciones AS R
             INNER JOIN reservaciones.cliente AS C ON C.id_cliente = R.id_cliente

        UNION ALL
        SELECT H.fecha,
               'Cambio de precio',
               P.nombre + ': de $' + CAST(H.precio_anterior AS VARCHAR(20))
               + ' a $' + CAST(H.precio_nuevo AS VARCHAR(20))
        FROM menu.historial_precio AS H
             INNER JOIN menu.platillo AS P ON P.id_platillo = H.id_platillo

        UNION ALL
        SELECT H.fecha,
               'Cambio de sueldo',
               M.nombre + ' ' + M.apellido + ': de $' + CAST(H.sueldo_anterior AS VARCHAR(20))
               + ' a $' + CAST(H.sueldo_nuevo AS VARCHAR(20))
        FROM personal.historial_sueldo AS H
             INNER JOIN personal.mesero AS M ON M.id_mesero = H.id_mesero

        UNION ALL
        SELECT CAST(A.fecha AS DATETIME),
               'Asistencia',
               M.nombre + ' ' + M.apellido + ' - ' + A.tipo
               + ISNULL(' (permiso ' + A.estado_permiso + ')', '')
        FROM personal.asistencia AS A
             INNER JOIN personal.mesero AS M ON M.id_mesero = A.id_mesero

        UNION ALL
        SELECT K.cerrado_en,
               'Corte de caja',
               'Corte #' + CAST(K.id_corte AS VARCHAR(10)) + ' - hecho por ' + G.nombre + ' ' + G.apellido
        FROM pedidos.corte_caja AS K
             INNER JOIN personal.gerente AS G ON G.id_gerente = K.id_gerente

        UNION ALL
        SELECT B.fecha,
               'Bitacora admin',
               B.accion + ' - ' + B.detalle + ' - por ' + B.ejecutado_por
        FROM seguridad.bitacora_admin AS B
    ) AS Actividad
    WHERE @p_horas IS NULL
       OR fecha >= DATEADD(HOUR, -@p_horas, GETDATE())
    ORDER BY fecha DESC;
END;
GO

-- 1.2 Revisa una orden completa: encabezado, platillos, cuenta, pago y factura.
--     @p_id_orden: NULL = la ultima orden registrada
CREATE OR ALTER PROCEDURE dbo.sp_rev_orden
    @p_id_orden INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @p_id_orden IS NULL
        SET @p_id_orden = (SELECT MAX(id_orden) FROM pedidos.orden);

    -- Encabezado
    SELECT O.id_orden, O.estado, O.fecha,
           M.numero_mesa AS mesa, M.zona,
           ME.nombre + ' ' + ME.apellido AS mesero,
           ISNULL((SELECT C.nombre + ' ' + C.apellido
                   FROM reservaciones.cliente AS C
                   WHERE C.id_cliente = O.id_cliente), '(sin cliente)') AS cliente,
           O.num_personas, O.origen
    FROM pedidos.orden AS O
         INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
         INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
    WHERE O.id_orden = @p_id_orden;

    -- Platillos
    SELECT P.nombre AS platillo, K.cantidad, K.precio_unitario,
           CAST(K.cantidad * K.precio_unitario AS DECIMAL(10,2)) AS importe
    FROM pedidos.contiene AS K
         INNER JOIN menu.platillo AS P ON P.id_platillo = K.id_platillo
    WHERE K.id_orden = @p_id_orden
    ORDER BY P.id_platillo;

    -- Cuenta (si ya se cobro)
    SELECT V.folio, V.subtotal, V.descuento_pct, V.monto_descuento,
           V.propina_pct, V.monto_propina, V.total,
           CASE WHEN V.id_corte IS NULL THEN 'Sin corte'
                ELSE 'Corte #' + CAST(V.id_corte AS VARCHAR(10)) END AS corte
    FROM pedidos.vw_cuentas AS V
    WHERE V.id_orden = @p_id_orden;

    -- Pago y factura
    SELECT FP.descripcion AS forma_pago, P.recibido, P.ultimos4,
           CASE WHEN P.recibido IS NOT NULL THEN P.recibido - V.total END AS cambio,
           (SELECT 'F-' + CAST(F.id_cuenta AS VARCHAR(10))
            FROM pedidos.factura AS F
            WHERE F.id_cuenta = V.id_cuenta) AS factura
    FROM pedidos.vw_cuentas AS V
         INNER JOIN pedidos.pago AS P ON P.id_cuenta = V.id_cuenta
         INNER JOIN pedidos.forma_pago AS FP ON FP.id_forma_pago = P.id_forma_pago
    WHERE V.id_orden = @p_id_orden;
END;
GO

-- 1.3 Ventas de un dia: totales, por forma de pago, por mesero y platillos.
--     @p_fecha: NULL = hoy
CREATE OR ALTER PROCEDURE dbo.sp_rev_ventas
    @p_fecha DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @p_fecha IS NULL
        SET @p_fecha = CAST(GETDATE() AS DATE);

    -- Totales del dia
    SELECT @p_fecha AS dia,
           (SELECT COUNT(*) FROM pedidos.vw_cuentas
            WHERE CAST(fecha AS DATE) = @p_fecha) AS cuentas,
           (SELECT ISNULL(SUM(subtotal), 0) FROM pedidos.vw_cuentas
            WHERE CAST(fecha AS DATE) = @p_fecha) AS subtotal,
           (SELECT ISNULL(SUM(monto_descuento), 0) FROM pedidos.vw_cuentas
            WHERE CAST(fecha AS DATE) = @p_fecha) AS descuentos,
           (SELECT ISNULL(SUM(monto_propina), 0) FROM pedidos.vw_cuentas
            WHERE CAST(fecha AS DATE) = @p_fecha) AS propinas,
           (SELECT ISNULL(SUM(total), 0) FROM pedidos.vw_cuentas
            WHERE CAST(fecha AS DATE) = @p_fecha) AS total_cobrado;

    -- Por forma de pago
    SELECT FP.descripcion AS forma_pago,
           (SELECT COUNT(*)
            FROM pedidos.pago AS P
                 INNER JOIN pedidos.vw_cuentas AS V ON V.id_cuenta = P.id_cuenta
            WHERE P.id_forma_pago = FP.id_forma_pago
              AND CAST(V.fecha AS DATE) = @p_fecha) AS cuentas,
           (SELECT ISNULL(SUM(V.total), 0)
            FROM pedidos.pago AS P
                 INNER JOIN pedidos.vw_cuentas AS V ON V.id_cuenta = P.id_cuenta
            WHERE P.id_forma_pago = FP.id_forma_pago
              AND CAST(V.fecha AS DATE) = @p_fecha) AS total
    FROM pedidos.forma_pago AS FP;

    -- Por mesero
    SELECT ME.nombre + ' ' + ME.apellido AS mesero,
           (SELECT COUNT(*)
            FROM pedidos.orden AS O
                 INNER JOIN pedidos.vw_cuentas AS V ON V.id_orden = O.id_orden
            WHERE O.id_mesero = ME.id_mesero
              AND CAST(V.fecha AS DATE) = @p_fecha) AS cuentas,
           (SELECT ISNULL(SUM(V.total), 0)
            FROM pedidos.orden AS O
                 INNER JOIN pedidos.vw_cuentas AS V ON V.id_orden = O.id_orden
            WHERE O.id_mesero = ME.id_mesero
              AND CAST(V.fecha AS DATE) = @p_fecha) AS total
    FROM personal.mesero AS ME
    ORDER BY total DESC;

    -- Platillos vendidos ese dia (solo ordenes pagadas)
    SELECT T.platillo, T.vendidos
    FROM (SELECT P.nombre AS platillo,
                 (SELECT ISNULL(SUM(K.cantidad), 0)
                  FROM pedidos.contiene AS K
                       INNER JOIN pedidos.orden AS O ON O.id_orden = K.id_orden
                  WHERE K.id_platillo = P.id_platillo
                    AND O.estado = 'pagada'
                    AND CAST(O.fecha AS DATE) = @p_fecha) AS vendidos
          FROM menu.platillo AS P) AS T
    WHERE T.vendidos > 0
    ORDER BY T.vendidos DESC;
END;
GO


-- ============================================================
-- 2. QUIEN ESTA CONECTADO (comprueba la red)
--    Necesita ser administrador del servidor (sysadmin).
--    ip_del_cliente: 192.168.x.x = otra computadora
--                    <local machine> = esta laptop
-- ============================================================
SELECT S.session_id            AS sesion,
       S.login_name            AS usuario,
       S.host_name             AS computadora,
       C.client_net_address    AS ip_del_cliente,
       DB_NAME(S.database_id)  AS base,
       S.program_name          AS programa,
       S.login_time            AS conectado_desde,
       S.last_request_end_time AS ultima_actividad
FROM sys.dm_exec_sessions AS S
     INNER JOIN sys.dm_exec_connections AS C ON C.session_id = S.session_id
WHERE S.is_user_process = 1
ORDER BY S.login_time DESC;
GO


-- ============================================================
-- 3. RESUMEN: filas por tabla y cuanto cambio desde la instalacion
--    filas_iniciales = lo que dejan los scripts 01 a 05.
--    La columna "cambio" muestra lo que se ha registrado despues.
-- ============================================================
SELECT tabla,
       filas_ahora,
       filas_iniciales,
       filas_ahora - filas_iniciales AS cambio
FROM (
    SELECT 'personal.gerente' AS tabla,           COUNT(*) AS filas_ahora,  1 AS filas_iniciales FROM personal.gerente
    UNION ALL SELECT 'personal.mesero',           COUNT(*),  5 FROM personal.mesero
    UNION ALL SELECT 'personal.asistencia',       COUNT(*), 16 FROM personal.asistencia
    UNION ALL SELECT 'personal.historial_sueldo', COUNT(*),  0 FROM personal.historial_sueldo
    UNION ALL SELECT 'menu.menu',                 COUNT(*),  2 FROM menu.menu
    UNION ALL SELECT 'menu.platillo',             COUNT(*), 26 FROM menu.platillo
    UNION ALL SELECT 'menu.historial_precio',     COUNT(*),  1 FROM menu.historial_precio
    UNION ALL SELECT 'reservaciones.cliente',     COUNT(*),  3 FROM reservaciones.cliente
    UNION ALL SELECT 'reservaciones.mesa',        COUNT(*), 20 FROM reservaciones.mesa
    UNION ALL SELECT 'reservaciones.agenda',      COUNT(*),  4 FROM reservaciones.agenda
    UNION ALL SELECT 'reservaciones.reservacion', COUNT(*),  4 FROM reservaciones.reservacion
    UNION ALL SELECT 'pedidos.forma_pago',        COUNT(*),  2 FROM pedidos.forma_pago
    UNION ALL SELECT 'pedidos.orden',             COUNT(*),  8 FROM pedidos.orden
    UNION ALL SELECT 'pedidos.contiene',          COUNT(*), 27 FROM pedidos.contiene
    UNION ALL SELECT 'pedidos.cuenta',            COUNT(*),  6 FROM pedidos.cuenta
    UNION ALL SELECT 'pedidos.pago',              COUNT(*),  6 FROM pedidos.pago
    UNION ALL SELECT 'pedidos.factura',           COUNT(*),  1 FROM pedidos.factura
    UNION ALL SELECT 'pedidos.corte_caja',        COUNT(*),  0 FROM pedidos.corte_caja
    UNION ALL SELECT 'seguridad.bitacora_admin',  COUNT(*),  0 FROM seguridad.bitacora_admin
) AS Resumen
ORDER BY tabla;
GO


-- ============================================================
-- 4. MONITOR: LO QUE SE ESTA REGISTRANDO (solo lee)
--    Ejecuta de nuevo cualquiera de estas para ver lo nuevo.
-- ============================================================

-- 4.1 Todo lo registrado (lo mas nuevo primero)
EXEC dbo.sp_rev_actividad @p_horas = 1;       -- ultima hora
EXEC dbo.sp_rev_actividad @p_horas = 24;      -- ultimo dia
EXEC dbo.sp_rev_actividad;                    -- todo
GO

-- 4.2 Detalle de una orden: la ultima registrada, o una en concreto
EXEC dbo.sp_rev_orden;
EXEC dbo.sp_rev_orden @p_id_orden = 7;
GO

-- 4.3 Ventas de hoy y de un dia en concreto (los datos de ejemplo son del 5 y 6 de dic)
EXEC dbo.sp_rev_ventas;
EXEC dbo.sp_rev_ventas @p_fecha = '20261206';
GO

-- 4.4 Mesas ahora mismo
SELECT numero_mesa AS mesa, zona, capacidad,
       CASE WHEN ordenes_abiertas > 0 THEN 'OCUPADA' ELSE 'libre' END AS estado
FROM reservaciones.vw_estado_mesas
ORDER BY numero_mesa;
GO

-- 4.5 Ordenes abiertas ahora mismo, con lo que llevan consumido
SELECT O.id_orden, M.numero_mesa AS mesa, M.zona,
       ME.nombre + ' ' + ME.apellido AS mesero,
       ISNULL(C.nombre + ' ' + C.apellido, '(sin cliente)') AS cliente,
       O.num_personas, O.origen, O.fecha,
       (SELECT ISNULL(SUM(K.cantidad * K.precio_unitario), 0)
        FROM pedidos.contiene AS K
        WHERE K.id_orden = O.id_orden) AS consumo_actual
FROM pedidos.orden AS O
     INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
     INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
     LEFT JOIN reservaciones.cliente AS C ON C.id_cliente = O.id_cliente
WHERE O.estado = 'abierta'
ORDER BY O.fecha DESC;
GO

-- 4.6 Ultimas 20 cuentas cobradas
SELECT TOP 20
       V.folio, V.fecha, M.numero_mesa AS mesa,
       ME.nombre + ' ' + ME.apellido AS mesero,
       V.subtotal, V.descuento_pct, V.propina_pct, V.total,
       FP.descripcion AS forma_pago,
       CASE WHEN V.id_corte IS NULL THEN 'Sin corte'
            ELSE 'Corte #' + CAST(V.id_corte AS VARCHAR(10)) END AS corte
FROM pedidos.vw_cuentas AS V
     INNER JOIN pedidos.orden AS O ON O.id_orden = V.id_orden
     INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
     INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
     INNER JOIN pedidos.pago AS P ON P.id_cuenta = V.id_cuenta
     INNER JOIN pedidos.forma_pago AS FP ON FP.id_forma_pago = P.id_forma_pago
ORDER BY V.fecha DESC;
GO

-- 4.7 Lo cobrado que todavia no entra a un corte de caja
SELECT * FROM pedidos.vw_corte_dia;
GO

-- 4.8 Reservaciones que vienen
SELECT R.id_reservacion, C.nombre + ' ' + C.apellido AS cliente,
       R.fecha_hora, R.num_personas, R.estado
FROM reservaciones.vw_reservaciones AS R
     INNER JOIN reservaciones.cliente AS C ON C.id_cliente = R.id_cliente
WHERE R.estado IN ('pendiente', 'confirmada')
  AND R.fecha >= CAST(GETDATE() AS DATE)
ORDER BY R.fecha_hora;
GO

-- 4.8b Agenda: cuantas reservaciones y personas hay en cada fecha y hora
SELECT * FROM reservaciones.vw_agenda ORDER BY fecha, hora;
GO

-- 4.8c Recibos de todos los meseros (lo que ve el gerente en la pestana Recibos)
SELECT folio, fecha, numero_mesa, mesero, cliente, forma_pago, recibido, cambio, total
FROM pedidos.vw_recibos
ORDER BY fecha DESC;
GO

-- 4.9 Permisos que esperan respuesta del gerente
SELECT * FROM personal.vw_asistencia WHERE estado_permiso = 'pendiente';
GO


-- ============================================================
-- 5. VER LAS TABLAS (selecciona una linea y F5)
-- ============================================================

-- Catalogos (casi no cambian)
SELECT * FROM personal.gerente;
SELECT * FROM personal.mesero;
SELECT * FROM reservaciones.mesa ORDER BY numero_mesa;
SELECT * FROM reservaciones.cliente;
SELECT * FROM menu.menu;
SELECT * FROM menu.platillo ORDER BY id_platillo;
SELECT * FROM pedidos.forma_pago;

-- Lo que se va registrando (lo mas nuevo primero)
SELECT TOP 20 * FROM pedidos.orden             ORDER BY id_orden DESC;
SELECT TOP 20 * FROM pedidos.contiene          ORDER BY id_orden DESC, id_platillo;
SELECT TOP 20 * FROM pedidos.cuenta            ORDER BY id_cuenta DESC;
SELECT TOP 20 * FROM pedidos.pago              ORDER BY id_pago DESC;
SELECT TOP 20 * FROM pedidos.factura           ORDER BY id_factura DESC;
SELECT TOP 20 * FROM pedidos.corte_caja        ORDER BY id_corte DESC;
SELECT TOP 20 * FROM reservaciones.reservacion ORDER BY id_reservacion DESC;
SELECT TOP 20 * FROM reservaciones.agenda      ORDER BY fecha DESC, hora DESC;
SELECT TOP 20 * FROM personal.asistencia       ORDER BY fecha DESC, id_asistencia DESC;
SELECT TOP 20 * FROM personal.historial_sueldo ORDER BY id_hist_sueldo DESC;
SELECT TOP 20 * FROM menu.historial_precio     ORDER BY id_hist_precio DESC;
SELECT TOP 20 * FROM seguridad.bitacora_admin  ORDER BY id_bitacora DESC;
GO


-- ============================================================
-- 6. VISTAS (los reportes del gerente)
-- ============================================================
SELECT * FROM reservaciones.vw_estado_mesas ORDER BY numero_mesa;
SELECT * FROM menu.vw_menu_aprobado;
SELECT * FROM pedidos.vw_cuenta_subtotal;
SELECT * FROM pedidos.vw_cuentas;
SELECT * FROM pedidos.vw_corte_dia;
SELECT * FROM pedidos.vw_cortes;
SELECT * FROM personal.vw_ventas_mesero ORDER BY vendido DESC;
SELECT * FROM personal.vw_ventas_mesero_hoy ORDER BY vendido DESC;
SELECT * FROM personal.vw_asistencia ORDER BY fecha DESC;
SELECT * FROM personal.vw_resumen_asistencia;
SELECT * FROM menu.vw_platillos_vendidos ORDER BY vendidos DESC;
SELECT * FROM menu.vw_cambios_precio ORDER BY fecha DESC;
SELECT * FROM personal.vw_cambios_sueldo ORDER BY fecha DESC;
GO


-- ============================================================
-- 7. CONSULTAS CON JOIN
-- ============================================================

-- 7.1 Mesas y el mesero de su zona (LEFT JOIN: aparecen aunque no haya mesero)
SELECT M.numero_mesa AS mesa, M.zona, M.capacidad,
       ME.nombre + ' ' + ME.apellido AS mesero_de_la_zona
FROM reservaciones.mesa AS M
     LEFT JOIN personal.mesero AS ME ON ME.zona = M.zona AND ME.activo = 1
ORDER BY M.numero_mesa;
GO

-- 7.2 Cada platillo de cada orden (la tabla contiene une orden y platillo)
SELECT O.id_orden, O.estado, M.numero_mesa AS mesa,
       P.nombre AS platillo, K.cantidad, K.precio_unitario,
       K.cantidad * K.precio_unitario AS importe
FROM pedidos.orden AS O
     INNER JOIN pedidos.contiene AS K ON K.id_orden = O.id_orden
     INNER JOIN menu.platillo AS P ON P.id_platillo = K.id_platillo
     INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
ORDER BY O.id_orden DESC, P.nombre;
GO

-- 7.3 Ordenes con su cuenta (LEFT JOIN: las abiertas salen sin folio)
SELECT O.id_orden, O.estado, V.folio, V.total
FROM pedidos.orden AS O
     LEFT JOIN pedidos.vw_cuentas AS V ON V.id_orden = O.id_orden
ORDER BY O.id_orden DESC;
GO

-- 7.4 Facturas con los datos del cliente (el RFC se lee del cliente)
SELECT 'F-' + CAST(F.id_cuenta AS VARCHAR(10)) AS folio_factura,
       F.fecha, C.nombre + ' ' + C.apellido AS cliente,
       C.rfc, C.razon_social, F.uso_cfdi, V.total
FROM pedidos.factura AS F
     INNER JOIN pedidos.vw_cuentas AS V ON V.id_cuenta = F.id_cuenta
     INNER JOIN pedidos.orden AS O ON O.id_orden = V.id_orden
     INNER JOIN reservaciones.cliente AS C ON C.id_cliente = O.id_cliente;
GO

-- 7.5 Asistencias con el nombre del mesero
SELECT A.fecha, ME.nombre + ' ' + ME.apellido AS mesero, A.tipo, A.motivo, A.estado_permiso
FROM personal.asistencia AS A
     INNER JOIN personal.mesero AS ME ON ME.id_mesero = A.id_mesero
ORDER BY A.fecha DESC, ME.nombre;
GO

-- 7.6 Reservaciones con el nombre del cliente
SELECT R.id_reservacion, C.nombre + ' ' + C.apellido AS cliente,
       A.fecha, A.hora, R.num_personas, R.estado, R.creada
FROM reservaciones.reservacion AS R
     INNER JOIN reservaciones.agenda AS A ON A.id_agenda = R.id_agenda
     INNER JOIN reservaciones.cliente AS C ON C.id_cliente = R.id_cliente
ORDER BY A.fecha DESC, A.hora DESC;
GO


-- ============================================================
-- 8. SUBCONSULTAS
-- ============================================================

-- 8.1 Platillos con precio mayor al promedio
SELECT nombre, categoria, precio
FROM menu.platillo
WHERE precio > (SELECT AVG(precio) FROM menu.platillo)
ORDER BY precio DESC;
GO

-- 8.2 Platillos del menu principal (el id del menu sale de una subconsulta)
SELECT nombre, categoria, precio
FROM menu.platillo
WHERE id_menu = (SELECT id_menu FROM menu.menu WHERE nombre LIKE 'Men% Principal');
GO

-- 8.3 Meseros que han vendido mas que el promedio
SELECT mesero, vendido
FROM personal.vw_ventas_mesero
WHERE vendido > (SELECT AVG(vendido) FROM personal.vw_ventas_mesero)
ORDER BY vendido DESC;
GO

-- 8.4 Quien vendio mas y quien vendio menos
SELECT mesero, vendido
FROM personal.vw_ventas_mesero
WHERE vendido = (SELECT MAX(vendido) FROM personal.vw_ventas_mesero)
   OR vendido = (SELECT MIN(vendido) FROM personal.vw_ventas_mesero);
GO

-- 8.5 Cuentas con total mayor al promedio
SELECT folio, fecha, total
FROM pedidos.vw_cuentas
WHERE total > (SELECT AVG(total) FROM pedidos.vw_cuentas)
ORDER BY total DESC;
GO

-- 8.6 Clientes que nunca han tenido una orden (NOT IN)
SELECT id_cliente, nombre, apellido
FROM reservaciones.cliente
WHERE id_cliente NOT IN (SELECT id_cliente FROM pedidos.orden WHERE id_cliente IS NOT NULL);
GO

-- 8.7 Platillos que nunca se han pedido
SELECT id_platillo, nombre, categoria
FROM menu.platillo
WHERE id_platillo NOT IN (SELECT id_platillo FROM pedidos.contiene);
GO

-- 8.8 Mesas que nunca han tenido una orden
SELECT numero_mesa, zona, capacidad
FROM reservaciones.mesa
WHERE id_mesa NOT IN (SELECT id_mesa FROM pedidos.orden)
ORDER BY numero_mesa;
GO

-- 8.9 Subconsulta dentro del SELECT: cuantas reservaciones y ordenes tiene cada cliente
SELECT C.nombre + ' ' + C.apellido AS cliente,
       (SELECT COUNT(*) FROM reservaciones.reservacion AS R
        WHERE R.id_cliente = C.id_cliente) AS reservaciones,
       (SELECT COUNT(*) FROM pedidos.orden AS O
        WHERE O.id_cliente = C.id_cliente) AS ordenes
FROM reservaciones.cliente AS C;
GO

-- 8.10 EXISTS: meseros que tienen una orden abierta ahora
SELECT ME.nombre + ' ' + ME.apellido AS mesero, ME.zona
FROM personal.mesero AS ME
WHERE EXISTS (SELECT 1 FROM pedidos.orden AS O
              WHERE O.id_mesero = ME.id_mesero AND O.estado = 'abierta');
GO

-- 8.11 NOT EXISTS: meseros que no tienen ninguna falta
SELECT ME.nombre + ' ' + ME.apellido AS mesero
FROM personal.mesero AS ME
WHERE NOT EXISTS (SELECT 1 FROM personal.asistencia AS A
                  WHERE A.id_mesero = ME.id_mesero AND A.tipo = 'falta');
GO


-- ============================================================
-- 9. INSERT (datos de prueba, MODIFICA la base)
--    Todo lo que se crea aqui se borra con la seccion 14.
--    Los IF NOT EXISTS evitan duplicados si lo ejecutas dos veces.
-- ============================================================

-- 9.1 Cliente nuevo
IF NOT EXISTS (SELECT 1 FROM reservaciones.cliente WHERE email = 'prueba.revision@correo.com')
    INSERT INTO reservaciones.cliente (nombre, apellido, telefono, email)
    VALUES ('Prueba', 'Revision', '8100000000', 'prueba.revision@correo.com');

SELECT * FROM reservaciones.cliente WHERE email = 'prueba.revision@correo.com';
GO

-- 9.2 Reservacion para ese cliente (dentro de 5 dias a las 20:00)
--     Primero la fecha y hora en la agenda (si no existe), luego la reservacion
DECLARE @dia DATE = DATEADD(DAY, 5, CAST(GETDATE() AS DATE));

IF NOT EXISTS (SELECT 1 FROM reservaciones.agenda WHERE fecha = @dia AND hora = '20:00')
    INSERT INTO reservaciones.agenda (fecha, hora) VALUES (@dia, '20:00');

IF NOT EXISTS (SELECT 1 FROM reservaciones.reservacion
               WHERE id_cliente = (SELECT id_cliente FROM reservaciones.cliente
                                   WHERE email = 'prueba.revision@correo.com'))
    INSERT INTO reservaciones.reservacion (id_cliente, id_agenda, num_personas, estado)
    SELECT C.id_cliente,
           (SELECT id_agenda FROM reservaciones.agenda WHERE fecha = @dia AND hora = '20:00'),
           2, 'confirmada'
    FROM reservaciones.cliente AS C
    WHERE C.email = 'prueba.revision@correo.com';

SELECT * FROM reservaciones.vw_reservaciones
WHERE id_cliente = (SELECT id_cliente FROM reservaciones.cliente
                    WHERE email = 'prueba.revision@correo.com');
GO

-- 9.3 Mesero de prueba (sin usuario de SQL Server)
IF NOT EXISTS (SELECT 1 FROM personal.mesero WHERE nombre = 'PruebaMesero')
    INSERT INTO personal.mesero (nombre, apellido, zona, sueldo)
    VALUES ('PruebaMesero', 'Revision', 'Terraza', 8000.00);

SELECT * FROM personal.mesero WHERE nombre = 'PruebaMesero';
GO

-- 9.4 Asistencia de hoy para ese mesero
IF NOT EXISTS (SELECT 1 FROM personal.asistencia
               WHERE id_mesero = (SELECT id_mesero FROM personal.mesero WHERE nombre = 'PruebaMesero')
                 AND fecha = CAST(GETDATE() AS DATE))
    INSERT INTO personal.asistencia (id_mesero, fecha, tipo, motivo)
    SELECT id_mesero, CAST(GETDATE() AS DATE), 'retardo', 'Llego 10 minutos tarde'
    FROM personal.mesero
    WHERE nombre = 'PruebaMesero';

SELECT * FROM personal.vw_asistencia WHERE mesero LIKE 'PruebaMesero%';
GO

-- 9.5 Estos INSERT deben FALLAR: comprueban las restricciones (CHECK y UNIQUE).
--     Ejecutalos uno por uno; cada uno debe marcar un error en rojo.
INSERT INTO personal.mesero (nombre, apellido, zona, sueldo)
VALUES ('Error', 'Zona', 'Norte', 5000);                  -- la zona no existe (CHECK)

INSERT INTO pedidos.cuenta (id_orden, descuento_pct, propina_pct)
VALUES (7, 50, 0);                                        -- descuento mayor a 10 (CHECK)

INSERT INTO reservaciones.mesa (numero_mesa, zona, capacidad)
VALUES (1, '1', 4);                                       -- numero de mesa repetido (UNIQUE)
GO


-- ============================================================
-- 10. PROCEDIMIENTOS DE LA APP, probados como cada rol
--     Los procedimientos revisan quien los llama con USER_NAME().
--     EXECUTE AS USER te disfraza de ese usuario; REVERT te regresa.
-- ============================================================

-- 10.1 Quien soy segun el usuario (sp_mi_usuario)
EXEC seguridad.sp_mi_usuario;                         -- como administrador (dbo)

EXECUTE AS USER = 'gerente';
    EXEC seguridad.sp_mi_usuario;
REVERT;

EXECUTE AS USER = 'leo';
    EXEC seguridad.sp_mi_usuario;
REVERT;

EXECUTE AS USER = 'ana';
    EXEC seguridad.sp_mi_usuario;
REVERT;
GO

-- 10.2 Lo que ve un mesero (lionel, zona 1: tiene la mesa 1 ocupada)
EXECUTE AS USER = 'lionel';
    EXEC pedidos.sp_mesas_mesero;
    EXEC pedidos.sp_orden_de_mesa @p_id_mesa = 1;
    EXEC reservaciones.sp_reservaciones_hoy;
    EXEC pedidos.sp_clientes_registrados;   -- clientes que puede elegir al abrir una mesa
    EXEC pedidos.sp_mis_cobros;             -- historial de los recibos que ha cobrado
    EXEC personal.sp_mis_permisos;
REVERT;
GO

-- 10.3 Lo que ve un cliente (ana)
EXECUTE AS USER = 'ana';
    EXEC reservaciones.sp_mis_datos;
    EXEC reservaciones.sp_mis_reservaciones;
    EXEC pedidos.sp_mis_consumos;      -- historial de pagos
    EXEC pedidos.sp_recibos_nuevos;    -- notificaciones de recibos que aun no ha visto
    EXEC pedidos.sp_mesas_libres;      -- mesas donde se puede sentar
    EXEC pedidos.sp_mi_orden;          -- su mesa abierta (si tiene)
REVERT;
GO

-- 10.4 Un cliente (carlos) crea una reservacion, la ve y la cancela
DECLARE @cuando DATETIME = DATEADD(DAY, 10, GETDATE());
DECLARE @res INT;

EXECUTE AS USER = 'carlos';
    EXEC reservaciones.sp_crear_reservacion @cuando, 4;
REVERT;

-- Solo la creada hace menos de 10 minutos, para no tocar la reservacion original
SET @res = (SELECT TOP 1 id_reservacion
            FROM reservaciones.reservacion
            WHERE id_cliente = (SELECT id_cliente FROM reservaciones.cliente WHERE login_sql = 'carlos')
              AND estado = 'confirmada'
              AND creada >= DATEADD(MINUTE, -10, GETDATE())
            ORDER BY id_reservacion DESC);

EXECUTE AS USER = 'carlos';
    EXEC reservaciones.sp_mis_reservaciones;
    IF @res IS NOT NULL
        EXEC reservaciones.sp_cancelar_reservacion @res;
    EXEC reservaciones.sp_mis_reservaciones;
REVERT;
GO


-- ============================================================
-- 11. FLUJOS COMPLETOS (MODIFICAN la base; se limpian con la seccion 14)
-- ============================================================

-- 11.1 Venta completa de un mesero: abrir mesa, pedir, quitar, cobrar.
--      Usa la mesa @mesa (debe estar libre) y el mesero de su zona.
DECLARE @mesa INT = 8;
DECLARE @personas INT = 3;
DECLARE @login VARCHAR(50);
DECLARE @orden INT;
DECLARE @no_disponible INT;

SET @login = (SELECT TOP 1 login_sql
              FROM personal.mesero
              WHERE zona = (SELECT zona FROM reservaciones.mesa WHERE id_mesa = @mesa)
                AND activo = 1 AND login_sql IS NOT NULL
              ORDER BY id_mesero);

IF @login IS NULL
BEGIN
    RAISERROR('No hay un mesero con usuario en la zona de esa mesa.', 16, 1);
    RETURN;
END
IF EXISTS (SELECT 1 FROM pedidos.orden WHERE id_mesa = @mesa AND estado = 'abierta')
BEGIN
    RAISERROR('La mesa %d ya esta ocupada. Cambia @mesa por una libre (vw_estado_mesas).', 16, 1, @mesa);
    RETURN;
END

-- 1. El mesero abre la mesa
EXECUTE AS USER = @login;
    EXEC pedidos.sp_abrir_mesa @p_id_mesa = @mesa, @p_num_personas = @personas;
REVERT;

SET @orden = (SELECT TOP 1 id_orden FROM pedidos.orden
              WHERE id_mesa = @mesa AND estado = 'abierta'
              ORDER BY id_orden DESC);

-- 2. Agrega y quita platillos
EXECUTE AS USER = @login;
    EXEC pedidos.sp_agregar_platillo @p_id_orden = @orden, @p_id_platillo = 8,  @p_cantidad = 1;   -- pizza
    EXEC pedidos.sp_agregar_platillo @p_id_orden = @orden, @p_id_platillo = 20, @p_cantidad = 3;   -- cerveza
    EXEC pedidos.sp_agregar_platillo @p_id_orden = @orden, @p_id_platillo = 17, @p_cantidad = 2;   -- refresco
    EXEC pedidos.sp_quitar_platillo  @p_id_orden = @orden, @p_id_platillo = 17, @p_cantidad = 1;   -- quita uno
    EXEC pedidos.sp_detalle_orden    @p_id_orden = @orden;
REVERT;

-- 3. Un platillo de un menu NO aprobado debe rechazarse ("Ese platillo no esta disponible")
SET @no_disponible = (SELECT TOP 1 P.id_platillo
                      FROM menu.platillo AS P
                           INNER JOIN menu.menu AS MN ON MN.id_menu = P.id_menu
                      WHERE MN.estado <> 'aprobado'
                      ORDER BY P.id_platillo);
IF @no_disponible IS NOT NULL
BEGIN
    EXECUTE AS USER = @login;
        EXEC pedidos.sp_agregar_platillo @p_id_orden = @orden, @p_id_platillo = @no_disponible, @p_cantidad = 1;
    REVERT;
END

-- 4. Cobra: 10% de propina, 5% de descuento, efectivo (recibe 1000)
EXECUTE AS USER = @login;
    EXEC pedidos.sp_cobrar @p_id_orden = @orden, @p_propina_pct = 10, @p_descuento_pct = 5,
                           @p_id_forma_pago = 1, @p_recibido = 1000;
REVERT;

-- 5. Revisar todo lo que quedo guardado
EXEC dbo.sp_rev_orden @p_id_orden = @orden;
GO


-- 11.2 Venta a un cliente registrado (ana): el MESERO abre la mesa a su nombre, ordena y
--      cobra con tarjeta. Ana recibe la notificacion de su recibo y pide factura.
--      (El cliente puede sentarse en una mesa, pero no ordena ni paga: eso lo hace el mesero.)
DECLARE @mesa INT = 17;
DECLARE @login VARCHAR(50);
DECLARE @ana INT = (SELECT id_cliente FROM reservaciones.cliente WHERE login_sql = 'ana');
DECLARE @orden INT;
DECLARE @cuenta INT;

SET @login = (SELECT TOP 1 login_sql
              FROM personal.mesero
              WHERE zona = (SELECT zona FROM reservaciones.mesa WHERE id_mesa = @mesa)
                AND activo = 1 AND login_sql IS NOT NULL
              ORDER BY id_mesero);

IF EXISTS (SELECT 1 FROM pedidos.orden WHERE id_mesa = @mesa AND estado = 'abierta')
BEGIN
    RAISERROR('La mesa %d ya esta ocupada. Cambia @mesa por una libre.', 16, 1, @mesa);
    RETURN;
END
IF EXISTS (SELECT 1 FROM pedidos.orden WHERE id_cliente = @ana AND estado = 'abierta')
BEGIN
    RAISERROR('Ana ya tiene una mesa abierta. Cobrala o cancelala primero.', 16, 1);
    RETURN;
END

-- 1. El mesero abre la mesa a nombre de ana
EXECUTE AS USER = @login;
    EXEC pedidos.sp_abrir_mesa @p_id_mesa = @mesa, @p_num_personas = 2, @p_id_cliente = @ana;
REVERT;

SET @orden = (SELECT TOP 1 id_orden FROM pedidos.orden
              WHERE id_mesa = @mesa AND estado = 'abierta'
              ORDER BY id_orden DESC);

-- 2. El mesero ordena y cobra con tarjeta (forma de pago 2)
EXECUTE AS USER = @login;
    EXEC pedidos.sp_agregar_platillo @p_id_orden = @orden, @p_id_platillo = 2,  @p_cantidad = 1;   -- nachos
    EXEC pedidos.sp_agregar_platillo @p_id_orden = @orden, @p_id_platillo = 5,  @p_cantidad = 2;   -- tacos
    EXEC pedidos.sp_agregar_platillo @p_id_orden = @orden, @p_id_platillo = 19, @p_cantidad = 2;   -- limonada
    EXEC pedidos.sp_cobrar @p_id_orden = @orden, @p_propina_pct = 15, @p_descuento_pct = 0,
                           @p_id_forma_pago = 2, @p_ultimos4 = '4242';
REVERT;

SET @cuenta = (SELECT id_cuenta FROM pedidos.cuenta WHERE id_orden = @orden);

-- 3. La cuenta todavia no la ve ana (visto_cliente = 0)
SELECT id_cuenta, id_orden, visto_cliente FROM pedidos.cuenta WHERE id_cuenta = @cuenta;

-- 4. Ana recibe la notificacion (la app la pide cada 10 segundos) y pide factura
EXECUTE AS USER = 'ana';
    EXEC pedidos.sp_recibos_nuevos;    -- sale el recibo nuevo y se marca como visto
    EXEC pedidos.sp_recibos_nuevos;    -- la segunda vez ya no sale nada
    EXEC pedidos.sp_solicitar_factura @p_id_cuenta = @cuenta, @p_uso_cfdi = 'G03';
    EXEC pedidos.sp_mis_consumos;
REVERT;

-- 5. El recibo aparece en el historial del mesero y en el del gerente
EXECUTE AS USER = @login;
    EXEC pedidos.sp_mis_cobros;
REVERT;
SELECT * FROM pedidos.vw_recibos WHERE id_cuenta = @cuenta;

EXEC dbo.sp_rev_orden @p_id_orden = @orden;
GO


-- 11.3 Permiso: el mesero lo pide y el gerente lo aprueba
DECLARE @id INT;

IF NOT EXISTS (SELECT 1 FROM personal.asistencia WHERE motivo = 'Prueba de revision')
BEGIN
    DECLARE @dia DATE = DATEADD(DAY, 30, CAST(GETDATE() AS DATE));
    EXECUTE AS USER = 'gigi';
        EXEC personal.sp_solicitar_permiso @p_fecha = @dia, @p_motivo = 'Prueba de revision';
        EXEC personal.sp_mis_permisos;
    REVERT;
END

SET @id = (SELECT id_asistencia FROM personal.asistencia WHERE motivo = 'Prueba de revision');

EXECUTE AS USER = 'gerente';
    EXEC personal.sp_resolver_permiso @p_id_asistencia = @id, @p_aprobar = 1;    -- 1 aprueba, 0 rechaza
REVERT;

SELECT * FROM personal.vw_asistencia WHERE id_asistencia = @id;
GO


-- 11.4 Gerente: cambia el sueldo del mesero de prueba (queda en el historial).
--      Antes ejecuta el INSERT 9.3.
DECLARE @mesero INT = (SELECT id_mesero FROM personal.mesero WHERE nombre = 'PruebaMesero');
DECLARE @nuevo DECIMAL(10,2);

IF @mesero IS NULL
BEGIN
    RAISERROR('Primero ejecuta el INSERT 9.3 (mesero de prueba).', 16, 1);
    RETURN;
END

SET @nuevo = (SELECT sueldo FROM personal.mesero WHERE id_mesero = @mesero) + 500;

EXECUTE AS USER = 'gerente';
    EXEC personal.sp_guardar_mesero @p_id_mesero = @mesero, @p_nombre = 'PruebaMesero',
         @p_apellido = 'Revision', @p_zona = 'Terraza', @p_sueldo = @nuevo, @p_activo = 1;
REVERT;

SELECT * FROM personal.vw_cambios_sueldo ORDER BY fecha DESC;
GO


-- 11.5 Gerente: crea un menu y un platillo de prueba, cambia el precio (historial)
--      y aprueba el menu un momento para verlo en vw_menu_aprobado.
--      OJO: mientras esta aprobado, el platillo de prueba se ve en la app.
DECLARE @menu INT;
DECLARE @platillo INT;

IF NOT EXISTS (SELECT 1 FROM menu.menu WHERE nombre = 'Menu de Prueba')
BEGIN
    EXECUTE AS USER = 'gerente';
        EXEC menu.sp_crear_menu @p_nombre = 'Menu de Prueba';
    REVERT;
END
SET @menu = (SELECT id_menu FROM menu.menu WHERE nombre = 'Menu de Prueba');

IF NOT EXISTS (SELECT 1 FROM menu.platillo WHERE nombre = 'Platillo de Prueba')
BEGIN
    EXECUTE AS USER = 'gerente';
        EXEC menu.sp_guardar_platillo @p_id_platillo = NULL, @p_id_menu = @menu,
             @p_categoria = 'Platos Fuertes', @p_nombre = 'Platillo de Prueba',
             @p_descripcion = 'Solo para revisar', @p_precio = 99.00, @p_activo = 1;
    REVERT;
END
SET @platillo = (SELECT id_platillo FROM menu.platillo WHERE nombre = 'Platillo de Prueba');

-- Cambio de precio: queda en menu.historial_precio
EXECUTE AS USER = 'gerente';
    EXEC menu.sp_guardar_platillo @p_id_platillo = @platillo, @p_id_menu = @menu,
         @p_categoria = 'Platos Fuertes', @p_nombre = 'Platillo de Prueba',
         @p_descripcion = 'Solo para revisar', @p_precio = 120.00, @p_activo = 1;
REVERT;

-- Aprobar el menu: ahora si aparece en el menu que ven mesero y cliente
EXECUTE AS USER = 'gerente';
    EXEC menu.sp_resolver_menu @p_id_menu = @menu, @p_aprobar = 1;
REVERT;

SELECT * FROM menu.vw_menu_aprobado WHERE menu = 'Menu de Prueba';

-- Desaprobar otra vez para que deje de verse en la app
EXECUTE AS USER = 'gerente';
    EXEC menu.sp_resolver_menu @p_id_menu = @menu, @p_aprobar = 0;
REVERT;

SELECT * FROM menu.vw_cambios_precio ORDER BY fecha DESC;
SELECT * FROM menu.menu WHERE id_menu = @menu;
GO


-- 11.6 OPCIONAL: corte de caja. Liga TODAS las cuentas sin corte a un corte nuevo.
--      Solo se permite un corte por dia. Se deshace con la seccion 14.
EXECUTE AS USER = 'gerente';
    EXEC pedidos.sp_corte_caja;
REVERT;

SELECT * FROM pedidos.vw_cortes;
SELECT * FROM pedidos.vw_corte_dia;
GO


-- ============================================================
-- 12. USUARIOS Y PERMISOS (solo lee)
-- ============================================================

-- 12.1 Usuarios del sistema: de que tabla salen y si el LOGIN esta habilitado
SELECT U.rol, U.login_sql, U.persona,
       CASE WHEN SP.name IS NULL THEN 'sin login en SQL Server'
            WHEN SP.is_disabled = 1 THEN 'deshabilitado'
            ELSE 'habilitado' END AS estado
FROM (
    SELECT 'gerente' AS rol, login_sql, nombre + ' ' + apellido AS persona
    FROM personal.gerente WHERE login_sql IS NOT NULL
    UNION ALL
    SELECT 'mesero', login_sql, nombre + ' ' + apellido
    FROM personal.mesero WHERE login_sql IS NOT NULL
    UNION ALL
    SELECT 'cliente', login_sql, nombre + ' ' + apellido
    FROM reservaciones.cliente WHERE login_sql IS NOT NULL
) AS U
     LEFT JOIN sys.server_principals AS SP ON SP.name = U.login_sql COLLATE DATABASE_DEFAULT
ORDER BY U.rol, U.login_sql;
GO

-- 12.2 Permisos de un usuario (cambia @usuario por gerente, leo, ana...)
DECLARE @usuario SYSNAME = 'leo';

SELECT USER_NAME(P.grantee_principal_id) AS usuario,
       P.permission_name AS permiso,
       P.state_desc AS estado,
       CASE WHEN P.class = 3 THEN 'esquema ' + SCHEMA_NAME(P.major_id)
            WHEN P.class = 1 THEN OBJECT_SCHEMA_NAME(P.major_id) + '.' + OBJECT_NAME(P.major_id)
            ELSE 'base de datos' END AS objeto
FROM sys.database_permissions AS P
WHERE P.grantee_principal_id = USER_ID(@usuario)
ORDER BY objeto, permiso;
GO

-- 12.3 Cada uno de estos DEBE fallar con "permission denied" (los roles estan limitados).
--      Ejecuta uno por uno.
EXECUTE AS USER = 'leo';                              -- un mesero no lee tablas
    SELECT * FROM personal.mesero;
REVERT;

EXECUTE AS USER = 'ana';                              -- un cliente no hace cortes de caja
    EXEC pedidos.sp_corte_caja;
REVERT;

EXECUTE AS USER = 'ana';                              -- un cliente no paga (solo el mesero cobra)
    EXEC pedidos.sp_cobrar @p_id_orden = 7, @p_propina_pct = 0, @p_descuento_pct = 0, @p_id_forma_pago = 1;
REVERT;

EXECUTE AS USER = 'ana';                              -- un cliente no agrega platillos (ordena el mesero)
    EXEC pedidos.sp_agregar_platillo @p_id_orden = 7, @p_id_platillo = 2, @p_cantidad = 1;
REVERT;

EXECUTE AS USER = 'leo';                              -- un mesero no administra personal
    EXEC personal.sp_guardar_mesero NULL, 'X', 'Y', '1', 1000, 1;
REVERT;

EXECUTE AS USER = 'gerente';                          -- el gerente no modifica ordenes
    UPDATE pedidos.orden SET estado = 'cancelada' WHERE id_orden = -1;
REVERT;
GO


-- ============================================================
-- 13. REVISIONES DE INTEGRIDAD (todas deben dar OK, con 0 problemas)
-- ============================================================
SELECT revision, problemas,
       CASE WHEN problemas = 0 THEN 'OK' ELSE 'REVISAR' END AS resultado
FROM (
    SELECT 'Ordenes pagadas sin cuenta' AS revision, COUNT(*) AS problemas
    FROM pedidos.orden
    WHERE estado = 'pagada'
      AND id_orden NOT IN (SELECT id_orden FROM pedidos.cuenta)

    UNION ALL
    SELECT 'Cuentas sin pago', COUNT(*)
    FROM pedidos.cuenta
    WHERE id_cuenta NOT IN (SELECT id_cuenta FROM pedidos.pago)

    UNION ALL
    SELECT 'Cuentas cuya orden no esta pagada', COUNT(*)
    FROM pedidos.cuenta AS C
         INNER JOIN pedidos.orden AS O ON O.id_orden = C.id_orden
    WHERE O.estado <> 'pagada'

    UNION ALL
    SELECT 'Mesas con mas de una orden abierta', COUNT(*)
    FROM pedidos.orden AS O
    WHERE O.estado = 'abierta'
      AND (SELECT COUNT(*) FROM pedidos.orden AS X
           WHERE X.id_mesa = O.id_mesa AND X.estado = 'abierta') > 1

    UNION ALL
    SELECT 'Ordenes atendidas por un mesero de otra zona', COUNT(*)
    FROM pedidos.orden AS O
         INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
         INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
    WHERE ME.zona <> M.zona

    UNION ALL
    SELECT 'Pagos en efectivo menores al total', COUNT(*)
    FROM pedidos.pago AS P
         INNER JOIN pedidos.vw_cuentas AS V ON V.id_cuenta = P.id_cuenta
    WHERE P.id_forma_pago = 1
      AND P.recibido IS NOT NULL
      AND P.recibido < V.total

    UNION ALL
    SELECT 'Ordenes cobradas sin platillos', COUNT(*)
    FROM pedidos.orden AS O
    WHERE O.estado = 'pagada'
      AND NOT EXISTS (SELECT 1 FROM pedidos.contiene AS K WHERE K.id_orden = O.id_orden)
) AS Revisiones;
GO


-- ============================================================
-- 14. LIMPIAR LOS DATOS DE PRUEBA (BORRA, se protege con @confirmar)
--     Borra lo que crearon las secciones 9, 10 y 11:
--       - ordenes con id mayor a 8 (los datos originales llegan a la 8),
--         con sus cuentas, pagos y facturas
--       - los cortes de caja de HOY (y suelta sus cuentas)
--       - el cliente, mesero, menu y platillo de prueba
--       - las reservaciones canceladas hoy y el permiso de prueba
--     OJO: tambien borra lo que se haya cobrado desde la app despues de
--     instalar. Para volver a empezar de cero es igual de facil correr
--     otra vez los scripts 01 a 05.
-- ============================================================
DECLARE @confirmar BIT = 0;          -- cambia a 1 para borrar

IF @confirmar = 0
BEGIN
    PRINT 'No se borro nada. Cambia @confirmar a 1 y ejecuta de nuevo este bloque.';
    RETURN;
END

-- Cortes de hoy: se sueltan las cuentas y se borran
UPDATE pedidos.cuenta
SET id_corte = NULL
WHERE id_corte IN (SELECT id_corte FROM pedidos.corte_caja
                   WHERE CAST(cerrado_en AS DATE) = CAST(GETDATE() AS DATE));

DELETE FROM pedidos.corte_caja
WHERE CAST(cerrado_en AS DATE) = CAST(GETDATE() AS DATE);

-- Ventas de prueba (primero lo que depende de la cuenta y la orden)
DELETE FROM pedidos.factura  WHERE id_cuenta IN (SELECT id_cuenta FROM pedidos.cuenta WHERE id_orden > 8);
DELETE FROM pedidos.pago     WHERE id_cuenta IN (SELECT id_cuenta FROM pedidos.cuenta WHERE id_orden > 8);
DELETE FROM pedidos.cuenta   WHERE id_orden > 8;
DELETE FROM pedidos.contiene WHERE id_orden > 8;
DELETE FROM pedidos.orden    WHERE id_orden > 8;

-- Reservaciones de prueba
DELETE FROM reservaciones.reservacion
WHERE id_cliente IN (SELECT id_cliente FROM reservaciones.cliente
                     WHERE email = 'prueba.revision@correo.com');

DELETE FROM reservaciones.reservacion
WHERE estado = 'cancelada'
  AND CAST(creada AS DATE) = CAST(GETDATE() AS DATE);

DELETE FROM reservaciones.cliente WHERE email = 'prueba.revision@correo.com';

-- Fechas de la agenda que se quedaron sin reservaciones
DELETE FROM reservaciones.agenda
WHERE id_agenda NOT IN (SELECT id_agenda FROM reservaciones.reservacion);

-- Personal de prueba
DELETE FROM personal.asistencia WHERE motivo = 'Prueba de revision';

DELETE FROM personal.asistencia
WHERE id_mesero IN (SELECT id_mesero FROM personal.mesero WHERE nombre = 'PruebaMesero');

DELETE FROM personal.historial_sueldo
WHERE id_mesero IN (SELECT id_mesero FROM personal.mesero WHERE nombre = 'PruebaMesero');

DELETE FROM personal.mesero WHERE nombre = 'PruebaMesero';

-- Menu de prueba
DELETE FROM menu.historial_precio
WHERE id_platillo IN (SELECT id_platillo FROM menu.platillo WHERE nombre = 'Platillo de Prueba');

DELETE FROM menu.platillo WHERE nombre = 'Platillo de Prueba';
DELETE FROM menu.menu     WHERE nombre = 'Menu de Prueba';

SELECT 'Datos de prueba borrados. Ejecuta la seccion 3 para comparar con los datos iniciales.' AS resultado;
GO

-- ============================================================
-- FIN
-- ============================================================
