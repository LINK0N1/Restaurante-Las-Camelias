-- ============================================================
-- RESTAURANTE LAS CAMELIAS
-- 03. Vistas (reportes y consultas que usa la interfaz)
-- ------------------------------------------------------------
-- Las vistas se calculan con lo que ya está guardado, así nunca se desfasan.
-- Se usan subconsultas para contar y sumar por mesero, por mesa o por platillo.
-- ============================================================

USE RestauranteLasCamelias;
GO

-- ------------------------------------------------------------
-- Estado de cada mesa: ocupada si tiene una orden abierta, si no, libre
-- ------------------------------------------------------------
CREATE VIEW reservaciones.vw_estado_mesas
AS
SELECT M.id_mesa,
       M.numero_mesa,
       M.zona,
       M.capacidad,
       (SELECT COUNT(*)
        FROM pedidos.orden AS O
        WHERE O.id_mesa = M.id_mesa
          AND O.estado = 'abierta') AS ordenes_abiertas
FROM reservaciones.mesa AS M;
GO

-- ------------------------------------------------------------
-- Reservaciones con su fecha y hora tomadas de la agenda
-- (fecha_hora junta las dos para que la interfaz la muestre igual)
-- ------------------------------------------------------------
CREATE VIEW reservaciones.vw_reservaciones
AS
SELECT R.id_reservacion,
       R.id_cliente,
       R.id_agenda,
       A.fecha,
       A.hora,
       CAST(A.fecha AS DATETIME) + CAST(A.hora AS DATETIME) AS fecha_hora,
       R.num_personas,
       R.estado,
       R.creada
FROM reservaciones.reservacion AS R
     INNER JOIN reservaciones.agenda AS A ON A.id_agenda = R.id_agenda;
GO

-- ------------------------------------------------------------
-- Agenda: cuántas reservaciones y personas hay en cada fecha y hora
-- ------------------------------------------------------------
CREATE VIEW reservaciones.vw_agenda
AS
SELECT A.id_agenda,
       A.fecha,
       A.hora,
       (SELECT COUNT(*)
        FROM reservaciones.reservacion AS R
        WHERE R.id_agenda = A.id_agenda) AS total_reservaciones,
       (SELECT COUNT(*)
        FROM reservaciones.reservacion AS R
        WHERE R.id_agenda = A.id_agenda
          AND R.estado IN ('pendiente', 'confirmada')) AS reservaciones_activas,
       (SELECT ISNULL(SUM(R.num_personas), 0)
        FROM reservaciones.reservacion AS R
        WHERE R.id_agenda = A.id_agenda
          AND R.estado IN ('pendiente', 'confirmada')) AS personas_esperadas
FROM reservaciones.agenda AS A;
GO

-- ------------------------------------------------------------
-- Menú que ve el cliente: solo platillos activos de menús aprobados
-- ------------------------------------------------------------
CREATE VIEW menu.vw_menu_aprobado
AS
SELECT P.id_platillo,
       P.categoria,
       P.nombre,
       P.descripcion,
       P.precio,
       MN.nombre AS menu
FROM menu.platillo AS P
     INNER JOIN menu.menu AS MN ON MN.id_menu = P.id_menu
WHERE P.activo = 1
  AND MN.estado = 'aprobado';
GO

-- ------------------------------------------------------------
-- Detalle de la orden: todo lo que pidió cada orden, con nombres.
-- La tabla pedidos.contiene guarda solo los números (id_orden, id_platillo);
-- esta vista la junta con la orden, la mesa, el mesero, el cliente y el platillo.
-- importe = cantidad x precio del momento; total_orden = suma de toda la orden.
--   Ver una orden:  SELECT * FROM pedidos.vw_detalle_orden WHERE id_orden = 7;
-- ------------------------------------------------------------
CREATE VIEW pedidos.vw_detalle_orden
AS
SELECT O.id_orden,
       O.fecha,
       O.estado,
       M.numero_mesa,
       M.zona,
       ME.nombre + ' ' + ME.apellido AS mesero,
       ISNULL((SELECT CL.nombre + ' ' + CL.apellido
               FROM reservaciones.cliente AS CL
               WHERE CL.id_cliente = O.id_cliente), 'Público general') AS cliente,
       O.num_personas,
       P.id_platillo,
       P.nombre AS platillo,
       P.categoria,
       D.cantidad,
       D.precio_unitario,
       CAST(D.cantidad * D.precio_unitario AS DECIMAL(10,2)) AS importe,
       (SELECT CAST(SUM(X.cantidad * X.precio_unitario) AS DECIMAL(10,2))
        FROM pedidos.contiene AS X
        WHERE X.id_orden = O.id_orden) AS total_orden
FROM pedidos.contiene AS D
     INNER JOIN pedidos.orden AS O ON O.id_orden = D.id_orden
     INNER JOIN menu.platillo AS P ON P.id_platillo = D.id_platillo
     INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
     INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero;
GO

-- ------------------------------------------------------------
-- Cuentas con sus montos calculados.
-- La tabla pedidos.cuenta solo guarda los porcentajes: el subtotal sale del
-- detalle de la orden, y descuento, propina y total se calculan aquí.
-- Paso 1: subtotal de cada cuenta
-- ------------------------------------------------------------
CREATE VIEW pedidos.vw_cuenta_subtotal
AS
SELECT C.id_cuenta,
       C.id_orden,
       C.fecha,
       C.id_corte,
       C.descuento_pct,
       C.propina_pct,
       (SELECT CAST(ISNULL(SUM(D.cantidad * D.precio_unitario), 0) AS DECIMAL(10,2))
        FROM pedidos.contiene AS D
        WHERE D.id_orden = C.id_orden) AS subtotal
FROM pedidos.cuenta AS C;
GO

-- Paso 2: descuento, propina, total y folio del recibo
CREATE VIEW pedidos.vw_cuentas
AS
SELECT S.id_cuenta,
       S.id_orden,
       'R-' + CAST(S.id_cuenta AS VARCHAR(10)) AS folio,
       S.fecha,
       S.id_corte,
       S.subtotal,
       S.descuento_pct,
       CAST(ROUND(S.subtotal * S.descuento_pct / 100.0, 2) AS DECIMAL(10,2)) AS monto_descuento,
       S.propina_pct,
       CAST(ROUND(S.subtotal * S.propina_pct / 100.0, 2) AS DECIMAL(10,2)) AS monto_propina,
       CAST(S.subtotal
            - ROUND(S.subtotal * S.descuento_pct / 100.0, 2)
            + ROUND(S.subtotal * S.propina_pct / 100.0, 2) AS DECIMAL(10,2)) AS total
FROM pedidos.vw_cuenta_subtotal AS S;
GO

-- ------------------------------------------------------------
-- Recibos: cada cuenta cobrada con su mesa, mesero, cliente y pago.
-- La usan el historial del cliente, el del mesero y el del gerente.
-- cambio = recibido - total (queda NULL si se pagó con tarjeta)
-- ------------------------------------------------------------
CREATE VIEW pedidos.vw_recibos
AS
SELECT C.id_cuenta,
       C.id_orden,
       C.folio,
       C.fecha,
       M.numero_mesa,
       O.id_mesero,
       ME.nombre + ' ' + ME.apellido AS mesero,
       O.id_cliente,
       ISNULL((SELECT CL.nombre + ' ' + CL.apellido
               FROM reservaciones.cliente AS CL
               WHERE CL.id_cliente = O.id_cliente), 'Público general') AS cliente,
       C.subtotal,
       C.descuento_pct,
       C.monto_descuento,
       C.propina_pct,
       C.monto_propina,
       C.total,
       FP.descripcion AS forma_pago,
       P.recibido,
       P.recibido - C.total AS cambio,
       P.ultimos4,
       (SELECT COUNT(*) FROM pedidos.factura AS F
        WHERE F.id_cuenta = C.id_cuenta) AS tiene_factura
FROM pedidos.vw_cuentas AS C
     INNER JOIN pedidos.orden AS O ON O.id_orden = C.id_orden
     INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
     INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
     INNER JOIN pedidos.pago AS P ON P.id_cuenta = C.id_cuenta
     INNER JOIN pedidos.forma_pago AS FP ON FP.id_forma_pago = P.id_forma_pago;
GO

-- ------------------------------------------------------------
-- Corte del día: lo cobrado que todavía no entra a un corte de caja
-- ------------------------------------------------------------
CREATE VIEW pedidos.vw_corte_dia
AS
SELECT (SELECT COUNT(*)
        FROM pedidos.vw_cuentas
        WHERE id_corte IS NULL) AS num_ordenes,
       (SELECT ISNULL(SUM(V.total), 0)
        FROM pedidos.vw_cuentas AS V
             INNER JOIN pedidos.pago AS P ON P.id_cuenta = V.id_cuenta
        WHERE V.id_corte IS NULL
          AND P.id_forma_pago = 1) AS total_efectivo,
       (SELECT ISNULL(SUM(V.total), 0)
        FROM pedidos.vw_cuentas AS V
             INNER JOIN pedidos.pago AS P ON P.id_cuenta = V.id_cuenta
        WHERE V.id_corte IS NULL
          AND P.id_forma_pago = 2) AS total_tarjeta,
       (SELECT ISNULL(SUM(monto_propina), 0)
        FROM pedidos.vw_cuentas
        WHERE id_corte IS NULL) AS total_propinas,
       (SELECT ISNULL(SUM(total), 0)
        FROM pedidos.vw_cuentas
        WHERE id_corte IS NULL) AS total;
GO

-- Cortes ya cerrados: los totales se suman de las cuentas de cada corte
CREATE VIEW pedidos.vw_cortes
AS
SELECT C.id_corte,
       CAST(C.cerrado_en AS DATE) AS fecha,
       G.nombre + ' ' + G.apellido AS gerente,
       (SELECT COUNT(*)
        FROM pedidos.vw_cuentas AS V
        WHERE V.id_corte = C.id_corte) AS num_ordenes,
       (SELECT ISNULL(SUM(V.total), 0)
        FROM pedidos.vw_cuentas AS V
             INNER JOIN pedidos.pago AS P ON P.id_cuenta = V.id_cuenta
        WHERE V.id_corte = C.id_corte
          AND P.id_forma_pago = 1) AS total_efectivo,
       (SELECT ISNULL(SUM(V.total), 0)
        FROM pedidos.vw_cuentas AS V
             INNER JOIN pedidos.pago AS P ON P.id_cuenta = V.id_cuenta
        WHERE V.id_corte = C.id_corte
          AND P.id_forma_pago = 2) AS total_tarjeta,
       (SELECT ISNULL(SUM(V.monto_propina), 0)
        FROM pedidos.vw_cuentas AS V
        WHERE V.id_corte = C.id_corte) AS total_propinas,
       (SELECT ISNULL(SUM(V.total), 0)
        FROM pedidos.vw_cuentas AS V
        WHERE V.id_corte = C.id_corte) AS total,
       C.cerrado_en
FROM pedidos.corte_caja AS C
     INNER JOIN personal.gerente AS G ON G.id_gerente = C.id_gerente;
GO

-- ------------------------------------------------------------
-- Quién vendió más y quién menos (todo el historial)
-- vendido = total cobrado sin la propina
-- ------------------------------------------------------------
CREATE VIEW personal.vw_ventas_mesero
AS
SELECT M.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       M.zona,
       (SELECT COUNT(*)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.vw_cuentas AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero) AS ordenes,
       (SELECT ISNULL(SUM(C.total - C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.vw_cuentas AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero) AS vendido,
       (SELECT ISNULL(SUM(C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.vw_cuentas AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero) AS propinas
FROM personal.mesero AS M;
GO

-- Lo mismo, solo con lo cobrado hoy
CREATE VIEW personal.vw_ventas_mesero_hoy
AS
SELECT M.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       M.zona,
       (SELECT COUNT(*)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.vw_cuentas AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero
          AND CAST(C.fecha AS DATE) = CAST(GETDATE() AS DATE)) AS ordenes,
       (SELECT ISNULL(SUM(C.total - C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.vw_cuentas AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero
          AND CAST(C.fecha AS DATE) = CAST(GETDATE() AS DATE)) AS vendido,
       (SELECT ISNULL(SUM(C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.vw_cuentas AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero
          AND CAST(C.fecha AS DATE) = CAST(GETDATE() AS DATE)) AS propinas
FROM personal.mesero AS M;
GO

-- ------------------------------------------------------------
-- Asistencias: detalle y resumen por mesero
-- ------------------------------------------------------------
CREATE VIEW personal.vw_asistencia
AS
SELECT A.id_asistencia,
       A.fecha,
       A.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       A.tipo,
       A.motivo,
       A.estado_permiso
FROM personal.asistencia AS A
     INNER JOIN personal.mesero AS M ON M.id_mesero = A.id_mesero;
GO

CREATE VIEW personal.vw_resumen_asistencia
AS
SELECT M.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'asistio') AS asistencias,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'retardo') AS retardos,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'falta') AS faltas,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'permiso'
          AND A.estado_permiso = 'aprobado') AS permisos_aprobados,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'permiso'
          AND A.estado_permiso = 'pendiente') AS permisos_pendientes
FROM personal.mesero AS M;
GO

-- ------------------------------------------------------------
-- Platillos más y menos vendidos (solo órdenes pagadas)
-- ------------------------------------------------------------
CREATE VIEW menu.vw_platillos_vendidos
AS
SELECT P.id_platillo,
       P.nombre,
       P.categoria,
       (SELECT ISNULL(SUM(D.cantidad), 0)
        FROM pedidos.contiene AS D
             INNER JOIN pedidos.orden AS O ON O.id_orden = D.id_orden
        WHERE D.id_platillo = P.id_platillo
          AND O.estado = 'pagada') AS vendidos,
       (SELECT ISNULL(SUM(D.cantidad * D.precio_unitario), 0)
        FROM pedidos.contiene AS D
             INNER JOIN pedidos.orden AS O ON O.id_orden = D.id_orden
        WHERE D.id_platillo = P.id_platillo
          AND O.estado = 'pagada') AS importe
FROM menu.platillo AS P;
GO

-- Historial de cambios de precio (los hace el gerente)
CREATE VIEW menu.vw_cambios_precio
AS
SELECT H.fecha,
       P.nombre AS platillo,
       H.precio_anterior,
       H.precio_nuevo
FROM menu.historial_precio AS H
     INNER JOIN menu.platillo AS P ON P.id_platillo = H.id_platillo;
GO

-- Historial de sueldos (los cambia el gerente)
CREATE VIEW personal.vw_cambios_sueldo
AS
SELECT H.fecha,
       M.nombre + ' ' + M.apellido AS mesero,
       H.sueldo_anterior,
       H.sueldo_nuevo
FROM personal.historial_sueldo AS H
     INNER JOIN personal.mesero AS M ON M.id_mesero = H.id_mesero;
GO

-- Revisar
SELECT * FROM reservaciones.vw_estado_mesas ORDER BY numero_mesa;
SELECT * FROM menu.vw_menu_aprobado;
SELECT * FROM pedidos.vw_cuentas;
SELECT * FROM pedidos.vw_corte_dia;
SELECT * FROM personal.vw_ventas_mesero ORDER BY vendido DESC;
SELECT * FROM personal.vw_resumen_asistencia;
SELECT * FROM menu.vw_platillos_vendidos ORDER BY vendidos DESC;
