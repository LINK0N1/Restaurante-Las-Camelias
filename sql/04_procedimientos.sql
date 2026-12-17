-- ============================================================
-- RESTAURANTE LAS CAMELIAS
-- 04. Procedimientos almacenados
-- ------------------------------------------------------------
-- Cada procedimiento sabe quién lo llama con USER_NAME(): el usuario de la
-- base se llama igual que su LOGIN, y ese nombre está en login_sql del
-- gerente, del mesero o del cliente. Así un mesero no puede tocar mesas de otra zona y un
-- cliente no puede tocar órdenes de otro cliente.
--
-- Los errores se avisan con RAISERROR y la interfaz los muestra tal cual.
-- Las operaciones que escriben en varias tablas van dentro de una
-- transacción (BEGIN TRAN ... COMMIT) y se deshacen con ROLLBACK si algo
-- no cuadra.
-- ============================================================

USE RestauranteLasCamelias;
GO

-- ============================================================
-- seguridad
-- ============================================================

-- Dice quién inició sesión y con qué rol (la interfaz lo usa para abrir el panel correcto)
CREATE OR ALTER PROCEDURE seguridad.sp_mi_usuario
AS
BEGIN
    SET NOCOUNT ON;
    -- El administrador (sysadmin) entra a la base como dbo
    IF USER_NAME() = 'dbo'
    BEGIN
        SELECT 'admin' AS rol, 0 AS id, 'Administrador' AS nombre, '' AS apellido, '' AS zona;
        RETURN;
    END

    -- El rol sale de la tabla donde está su login (no se guarda aparte)
    IF EXISTS (SELECT * FROM personal.gerente WHERE login_sql = USER_NAME())
        SELECT 'gerente' AS rol, id_gerente AS id, nombre, apellido, sucursal AS zona
        FROM personal.gerente
        WHERE login_sql = USER_NAME();

    IF EXISTS (SELECT * FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1)
        SELECT 'mesero' AS rol, id_mesero AS id, nombre, apellido, zona
        FROM personal.mesero
        WHERE login_sql = USER_NAME() AND activo = 1;

    IF EXISTS (SELECT * FROM reservaciones.cliente WHERE login_sql = USER_NAME())
        SELECT 'cliente' AS rol, id_cliente AS id, nombre, apellido, '' AS zona
        FROM reservaciones.cliente
        WHERE login_sql = USER_NAME();
END;
GO

-- ============================================================
-- pedidos: mesas y órdenes
-- ============================================================

-- Mesas de la zona del mesero, con su estado
CREATE OR ALTER PROCEDURE pedidos.sp_mesas_mesero
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo un mesero puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT V.id_mesa, V.numero_mesa, V.zona, V.capacidad, V.ordenes_abiertas
    FROM reservaciones.vw_estado_mesas AS V
    WHERE V.zona = (SELECT zona FROM personal.mesero WHERE id_mesero = @v_yo_mesero)
    ORDER BY V.numero_mesa;
END;
GO

-- Mesas libres en este momento
CREATE OR ALTER PROCEDURE pedidos.sp_mesas_libres
AS
BEGIN
    SET NOCOUNT ON;
    -- Mesas sin orden abierta (para el cliente que llega)
    SELECT id_mesa, numero_mesa, zona, capacidad
    FROM reservaciones.vw_estado_mesas
    WHERE ordenes_abiertas = 0
    ORDER BY capacidad, numero_mesa;
END;
GO

-- Reservaciones de hoy que todavía no llegan (el mesero elige a cuál le abre la mesa)
CREATE OR ALTER PROCEDURE reservaciones.sp_reservaciones_hoy
AS
BEGIN
    SET NOCOUNT ON;
    SELECT R.id_reservacion,
           C.nombre + ' ' + C.apellido AS cliente,
           R.fecha_hora,
           R.num_personas
    FROM reservaciones.vw_reservaciones AS R
         INNER JOIN reservaciones.cliente AS C ON C.id_cliente = R.id_cliente
    WHERE R.estado IN ('pendiente', 'confirmada')
      AND R.fecha = CAST(GETDATE() AS DATE)
    ORDER BY R.fecha_hora;
END;
GO

-- Abre una mesa: crea la orden.
--   Mesero: mesas de su zona; puede ligarla a una reservación de hoy o a un cliente registrado.
--   Cliente: se sienta en una mesa libre; la orden queda a su nombre y la atiende un mesero de esa zona.
--   (El cliente solo abre la mesa: ordenar y cobrar lo hace el mesero.)
CREATE OR ALTER PROCEDURE pedidos.sp_abrir_mesa
    @p_id_mesa INT,
    @p_num_personas INT,
    @p_id_reservacion INT = NULL,
    @p_id_cliente INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol NOT IN ('mesero', 'cliente')
    BEGIN
        RAISERROR('Solo un mesero o un cliente puede abrir una mesa.', 16, 1);
        RETURN;
    END
    DECLARE @v_zona VARCHAR(10), @v_capacidad INT, @v_cliente INT, @v_orden INT;
    DECLARE @v_mesero INT, @v_origen VARCHAR(10);

    SELECT @v_zona = zona, @v_capacidad = capacidad
    FROM reservaciones.mesa WHERE id_mesa = @p_id_mesa;

    IF @v_zona IS NULL
    BEGIN
        RAISERROR('La mesa no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero'
    BEGIN
        IF @v_zona <> (SELECT zona FROM personal.mesero WHERE id_mesero = @v_yo_mesero)
        BEGIN
            RAISERROR('La mesa no pertenece a tu zona.', 16, 1);
            RETURN;
        END
        SET @v_mesero = @v_yo_mesero;
        SET @v_origen = 'mesero';
    END
    ELSE
    BEGIN
        -- El cliente se sienta: lo atiende un mesero activo de la zona de esa mesa
        SELECT TOP 1 @v_mesero = id_mesero
        FROM personal.mesero
        WHERE zona = @v_zona AND activo = 1
        ORDER BY id_mesero;

        IF @v_mesero IS NULL
        BEGIN
            RAISERROR('No hay mesero activo en esa zona.', 16, 1);
            RETURN;
        END
        SET @v_origen = 'cliente';
    END
    IF @p_num_personas IS NULL OR @p_num_personas <= 0
    BEGIN
        RAISERROR('Escribe un número de personas válido.', 16, 1);
        RETURN;
    END
    IF @p_num_personas > @v_capacidad
    BEGIN
        RAISERROR('El número de personas excede la capacidad de la mesa.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM pedidos.orden WHERE id_mesa = @p_id_mesa AND estado = 'abierta')
    BEGIN
        RAISERROR('La mesa ya está ocupada.', 16, 1);
        RETURN;
    END

    -- Cliente registrado (opcional, lo elige el mesero): así le llega la notificación de su recibo.
    -- Si el que abre es el cliente, la orden siempre queda a su nombre.
    IF @v_rol = 'cliente'
        SET @v_cliente = @v_yo_cliente;
    ELSE IF @p_id_cliente IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT * FROM reservaciones.cliente WHERE id_cliente = @p_id_cliente)
        BEGIN
            RAISERROR('El cliente no existe.', 16, 1);
            RETURN;
        END
        SET @v_cliente = @p_id_cliente;
    END

    -- Si llegó el cliente de una reservación, la orden queda a su nombre
    IF @p_id_reservacion IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT * FROM reservaciones.vw_reservaciones
                       WHERE id_reservacion = @p_id_reservacion
                         AND fecha = CAST(GETDATE() AS DATE)
                         AND estado IN ('pendiente', 'confirmada'))
        BEGIN
            RAISERROR('La reservación no es de hoy o ya no está activa.', 16, 1);
            RETURN;
        END
        IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM reservaciones.reservacion
                                              WHERE id_reservacion = @p_id_reservacion
                                                AND id_cliente = @v_yo_cliente)
        BEGIN
            RAISERROR('Esa reservación no es tuya.', 16, 1);
            RETURN;
        END
        SELECT @v_cliente = id_cliente FROM reservaciones.reservacion
        WHERE id_reservacion = @p_id_reservacion;
    END

    IF @v_cliente IS NOT NULL
       AND EXISTS (SELECT * FROM pedidos.orden WHERE id_cliente = @v_cliente AND estado = 'abierta')
    BEGIN
        RAISERROR('Ese cliente ya tiene una mesa abierta.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        INSERT INTO pedidos.orden (id_mesa, id_mesero, id_cliente, num_personas, origen)
        VALUES (@p_id_mesa, @v_mesero, @v_cliente, @p_num_personas, @v_origen);
        SET @v_orden = SCOPE_IDENTITY();

        IF @p_id_reservacion IS NOT NULL
            UPDATE reservaciones.reservacion SET estado = 'cumplida'
            WHERE id_reservacion = @p_id_reservacion;

        -- Si otro mesero abrió la misma mesa al mismo tiempo, se deshace todo
        IF (SELECT COUNT(*) FROM pedidos.orden WHERE id_mesa = @p_id_mesa AND estado = 'abierta') > 1
        BEGIN
            ROLLBACK;
            RAISERROR('Alguien más acaba de abrir esta mesa.', 16, 1);
            RETURN;
        END
    COMMIT;

    SELECT @v_orden AS id_orden;
END;
GO

-- Orden abierta de una mesa
CREATE OR ALTER PROCEDURE pedidos.sp_orden_de_mesa
    @p_id_mesa INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    DECLARE @v_orden INT;

    SELECT TOP 1 @v_orden = id_orden
    FROM pedidos.orden
    WHERE id_mesa = @p_id_mesa AND estado = 'abierta'
    ORDER BY id_orden DESC;

    IF @v_orden IS NULL
    BEGIN
        RAISERROR('La mesa no tiene una orden abierta.', 16, 1);
        RETURN;
    END
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @v_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @v_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @v_orden
                                           AND M.zona = (SELECT zona FROM personal.mesero
                                                         WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END

    SELECT O.id_orden, O.num_personas, O.id_cliente,
           ISNULL((SELECT C.nombre + ' ' + C.apellido
                   FROM reservaciones.cliente AS C
                   WHERE C.id_cliente = O.id_cliente), '') AS cliente
    FROM pedidos.orden AS O
    WHERE O.id_orden = @v_orden;
END;
GO

-- Orden abierta del cliente que llama (si tiene)
CREATE OR ALTER PROCEDURE pedidos.sp_mi_orden
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT TOP 1 O.id_orden, O.num_personas, M.numero_mesa, M.zona,
           ME.nombre + ' ' + ME.apellido AS mesero
    FROM pedidos.orden AS O
         INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
         INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
    WHERE O.id_cliente = @v_yo_cliente
      AND O.estado = 'abierta'
    ORDER BY O.id_orden DESC;
END;
GO

-- Agrega un platillo a la orden (si ya estaba, suma la cantidad)
CREATE OR ALTER PROCEDURE pedidos.sp_agregar_platillo
    @p_id_orden INT,
    @p_id_platillo INT,
    @p_cantidad INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.zona = (SELECT zona FROM personal.mesero
                                                         WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    IF @p_cantidad IS NULL OR @p_cantidad <= 0
    BEGIN
        RAISERROR('La cantidad debe ser mayor a cero.', 16, 1);
        RETURN;
    END
    -- Solo platillos activos de un menú aprobado
    IF NOT EXISTS (SELECT * FROM menu.vw_menu_aprobado WHERE id_platillo = @p_id_platillo)
    BEGIN
        RAISERROR('Ese platillo no está disponible.', 16, 1);
        RETURN;
    END

    IF EXISTS (SELECT * FROM pedidos.contiene
               WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo)
        UPDATE pedidos.contiene
        SET cantidad = cantidad + @p_cantidad
        WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo;
    ELSE
        -- Se copia el precio de hoy: si después cambia, esta orden no se mueve
        INSERT INTO pedidos.contiene (id_orden, id_platillo, cantidad, precio_unitario)
        SELECT @p_id_orden, id_platillo, @p_cantidad, precio
        FROM menu.platillo
        WHERE id_platillo = @p_id_platillo;
END;
GO

-- Quita platillos de la orden (si llega a 0 se borra la línea)
CREATE OR ALTER PROCEDURE pedidos.sp_quitar_platillo
    @p_id_orden INT,
    @p_id_platillo INT,
    @p_cantidad INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.zona = (SELECT zona FROM personal.mesero
                                                         WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    -- Si se quitan todos, se borra la línea; si no, solo baja la cantidad
    DELETE FROM pedidos.contiene
    WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo
      AND cantidad <= @p_cantidad;

    UPDATE pedidos.contiene
    SET cantidad = cantidad - @p_cantidad
    WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo;
END;
GO

-- Platillos de una orden
CREATE OR ALTER PROCEDURE pedidos.sp_detalle_orden
    @p_id_orden INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.zona = (SELECT zona FROM personal.mesero
                                                         WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END

    SELECT D.id_platillo, P.nombre, D.cantidad, D.precio_unitario,
           CAST(D.cantidad * D.precio_unitario AS DECIMAL(10,2)) AS importe
    FROM pedidos.contiene AS D
         INNER JOIN menu.platillo AS P ON P.id_platillo = D.id_platillo
    WHERE D.id_orden = @p_id_orden
    ORDER BY P.id_platillo;
END;
GO

-- Libera una mesa abierta por error (solo si la orden está vacía)
CREATE OR ALTER PROCEDURE pedidos.sp_cancelar_orden
    @p_id_orden INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.zona = (SELECT zona FROM personal.mesero
                                                         WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM pedidos.contiene WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('Primero quita los platillos de la orden.', 16, 1);
        RETURN;
    END

    UPDATE pedidos.orden SET estado = 'cancelada' WHERE id_orden = @p_id_orden;
END;
GO

-- Cobra la cuenta: crea la cuenta y su pago; la mesa queda libre
CREATE OR ALTER PROCEDURE pedidos.sp_cobrar
    @p_id_orden INT,
    @p_propina_pct INT,
    @p_descuento_pct INT,
    @p_id_forma_pago INT,
    @p_recibido DECIMAL(10,2) = NULL,
    @p_ultimos4 CHAR(4) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    -- Solo el mesero cobra (el cliente ya no paga desde su pantalla)
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo el mesero puede hacer esto.', 16, 1);
        RETURN;
    END
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.zona = (SELECT zona FROM personal.mesero
                                                         WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    DECLARE @v_subtotal DECIMAL(10,2), @v_descuento DECIMAL(10,2), @v_propina DECIMAL(10,2);
    DECLARE @v_total DECIMAL(10,2), @v_cuenta INT;

    IF @p_descuento_pct NOT BETWEEN 0 AND 10
    BEGIN
        RAISERROR('El descuento máximo es 10 por ciento.', 16, 1);
        RETURN;
    END
    IF @p_propina_pct NOT BETWEEN 0 AND 25
    BEGIN
        RAISERROR('La propina debe estar entre 0 y 25 por ciento.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.forma_pago WHERE id_forma_pago = @p_id_forma_pago)
    BEGIN
        RAISERROR('Forma de pago no válida.', 16, 1);
        RETURN;
    END

    SELECT @v_subtotal = ISNULL(SUM(cantidad * precio_unitario), 0)
    FROM pedidos.contiene
    WHERE id_orden = @p_id_orden;

    IF @v_subtotal = 0
    BEGIN
        RAISERROR('La orden no tiene platillos.', 16, 1);
        RETURN;
    END

    -- Descuento y propina se calculan sobre el subtotal
    SET @v_descuento = ROUND(@v_subtotal * @p_descuento_pct / 100.0, 2);
    SET @v_propina   = ROUND(@v_subtotal * @p_propina_pct / 100.0, 2);
    SET @v_total     = @v_subtotal - @v_descuento + @v_propina;

    IF @p_id_forma_pago = 1 AND @p_recibido IS NOT NULL AND @p_recibido < @v_total
    BEGIN
        RAISERROR('El efectivo recibido no cubre el total.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        -- La cuenta solo guarda los porcentajes; los montos los calcula pedidos.vw_cuentas
        INSERT INTO pedidos.cuenta (id_orden, descuento_pct, propina_pct)
        VALUES (@p_id_orden, @p_descuento_pct, @p_propina_pct);
        SET @v_cuenta = SCOPE_IDENTITY();

        IF @p_id_forma_pago = 1
            INSERT INTO pedidos.pago (id_cuenta, id_forma_pago, recibido)
            VALUES (@v_cuenta, 1, @p_recibido);
        ELSE
            INSERT INTO pedidos.pago (id_cuenta, id_forma_pago, ultimos4)
            VALUES (@v_cuenta, @p_id_forma_pago, @p_ultimos4);

        UPDATE pedidos.orden SET estado = 'pagada' WHERE id_orden = @p_id_orden;

        -- El total que calcula la vista tiene que ser el mismo que se le cobró al cliente;
        -- si no coincide, se deshace todo
        IF (SELECT total FROM pedidos.vw_cuentas WHERE id_cuenta = @v_cuenta) <> @v_total
        BEGIN
            ROLLBACK;
            RAISERROR('El total no coincide. No se cobró nada.', 16, 1);
            RETURN;
        END
    COMMIT;

    -- Recibo: la cuenta con sus montos (folio R-id_cuenta)
    SELECT id_orden, id_cuenta, folio, subtotal, descuento_pct, monto_descuento,
           propina_pct, monto_propina, total
    FROM pedidos.vw_cuentas
    WHERE id_cuenta = @v_cuenta;
END;
GO

-- Factura de una cuenta pagada (usa los datos fiscales del cliente)
CREATE OR ALTER PROCEDURE pedidos.sp_solicitar_factura
    @p_id_cuenta INT,
    @p_uso_cfdi VARCHAR(4)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    DECLARE @v_orden INT, @v_cliente INT, @v_rfc VARCHAR(13), @v_razon VARCHAR(150);

    SELECT @v_orden = id_orden FROM pedidos.cuenta WHERE id_cuenta = @p_id_cuenta;
    IF @v_orden IS NULL
    BEGIN
        RAISERROR('La cuenta no existe.', 16, 1);
        RETURN;
    END
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @v_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @v_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @v_orden
                                           AND M.zona = (SELECT zona FROM personal.mesero
                                                         WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END

    SELECT @v_cliente = id_cliente FROM pedidos.orden WHERE id_orden = @v_orden;
    IF @v_cliente IS NULL
    BEGIN
        RAISERROR('La cuenta no tiene un cliente registrado; solo se puede dar recibo.', 16, 1);
        RETURN;
    END

    SELECT @v_rfc = rfc, @v_razon = razon_social
    FROM reservaciones.cliente WHERE id_cliente = @v_cliente;
    IF @v_rfc IS NULL OR @v_razon IS NULL
    BEGIN
        RAISERROR('El cliente no tiene RFC y razón social. Captúralos en Mis datos.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT * FROM pedidos.factura WHERE id_cuenta = @p_id_cuenta)
        INSERT INTO pedidos.factura (id_cuenta, uso_cfdi) VALUES (@p_id_cuenta, @p_uso_cfdi);

    -- RFC y razón social se leen del cliente (no se copian a la factura)
    SELECT 'F-' + CAST(F.id_cuenta AS VARCHAR(10)) AS folio,
           C.rfc, C.razon_social, F.uso_cfdi, F.fecha
    FROM pedidos.factura AS F
         INNER JOIN reservaciones.cliente AS C ON C.id_cliente = @v_cliente
    WHERE F.id_cuenta = @p_id_cuenta;
END;
GO

-- Cuentas pagadas del cliente, con su recibo y si ya tiene factura
CREATE OR ALTER PROCEDURE pedidos.sp_mis_consumos
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT id_cuenta, id_orden, folio, fecha, numero_mesa, mesero,
           subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total,
           forma_pago, recibido, cambio, ultimos4, tiene_factura
    FROM pedidos.vw_recibos
    WHERE id_cliente = @v_yo_cliente
    ORDER BY fecha DESC;
END;
GO

-- Notificación: recibos que el mesero cobró y el cliente todavía no ha visto.
-- Los regresa y los marca como vistos (los dos pasos van juntos en una transacción).
CREATE OR ALTER PROCEDURE pedidos.sp_recibos_nuevos
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    -- Hasta qué cuenta se avisa, para no marcar como vista una que llegue mientras tanto
    DECLARE @v_hasta INT = (SELECT MAX(id_cuenta) FROM pedidos.cuenta);

    BEGIN TRAN;
        SELECT R.id_cuenta, R.id_orden, R.folio, R.fecha, R.numero_mesa, R.mesero,
               R.subtotal, R.descuento_pct, R.monto_descuento, R.propina_pct, R.monto_propina, R.total,
               R.forma_pago, R.recibido, R.cambio, R.ultimos4, R.tiene_factura
        FROM pedidos.vw_recibos AS R
        WHERE R.id_cliente = @v_yo_cliente
          AND R.id_cuenta <= @v_hasta
          AND R.id_cuenta IN (SELECT id_cuenta FROM pedidos.cuenta WHERE visto_cliente = 0)
        ORDER BY R.fecha;

        UPDATE pedidos.cuenta SET visto_cliente = 1
        WHERE visto_cliente = 0
          AND id_cuenta <= @v_hasta
          AND id_orden IN (SELECT id_orden FROM pedidos.orden WHERE id_cliente = @v_yo_cliente);
    COMMIT;
END;
GO

-- Historial del mesero: todos los recibos que él ha cobrado
CREATE OR ALTER PROCEDURE pedidos.sp_mis_cobros
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo el mesero puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT id_cuenta, id_orden, folio, fecha, numero_mesa, mesero, cliente,
           subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total,
           forma_pago, recibido, cambio, ultimos4, tiene_factura
    FROM pedidos.vw_recibos
    WHERE id_mesero = @v_yo_mesero
    ORDER BY fecha DESC;
END;
GO

-- Clientes registrados, para que el mesero elija a quién atiende al abrir la mesa
CREATE OR ALTER PROCEDURE pedidos.sp_clientes_registrados
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo el mesero puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT id_cliente, nombre + ' ' + apellido AS cliente, email
    FROM reservaciones.cliente
    WHERE login_sql IS NOT NULL
    ORDER BY nombre, apellido;
END;
GO

-- ============================================================
-- reservaciones
-- ============================================================

-- El cliente reserva fecha, hora y personas (la mesa se elige al llegar)
CREATE OR ALTER PROCEDURE reservaciones.sp_crear_reservacion
    @p_fecha_hora DATETIME,
    @p_num_personas INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF @p_fecha_hora <= GETDATE()
    BEGIN
        RAISERROR('La reservación tiene que ser para una fecha y hora futura.', 16, 1);
        RETURN;
    END
    IF @p_num_personas <= 0
       OR @p_num_personas > (SELECT MAX(capacidad) FROM reservaciones.mesa)
    BEGIN
        RAISERROR('No hay mesas para ese número de personas.', 16, 1);
        RETURN;
    END
    -- Que ese día quede al menos una mesa de ese tamaño sin apartar
    IF (SELECT COUNT(*) FROM reservaciones.vw_reservaciones
        WHERE fecha = CAST(@p_fecha_hora AS DATE)
          AND estado IN ('pendiente', 'confirmada')
          AND num_personas >= @p_num_personas)
       >= (SELECT COUNT(*) FROM reservaciones.mesa WHERE capacidad >= @p_num_personas)
    BEGIN
        RAISERROR('Ya no hay mesas de ese tamaño para ese día.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM reservaciones.vw_reservaciones
               WHERE id_cliente = @v_yo_cliente
                 AND fecha = CAST(@p_fecha_hora AS DATE)
                 AND estado IN ('pendiente', 'confirmada'))
    BEGIN
        RAISERROR('Ya tienes una reservación ese día.', 16, 1);
        RETURN;
    END

    -- La fecha y hora se registran en la agenda (si todavía no existen) y la reservación apunta a ella
    DECLARE @v_fecha DATE = CAST(@p_fecha_hora AS DATE),
            @v_hora TIME(0) = CAST(@p_fecha_hora AS TIME(0)),
            @v_id_agenda INT, @v_id_reservacion INT;

    SET XACT_ABORT ON;
    BEGIN TRAN;
        SELECT @v_id_agenda = id_agenda FROM reservaciones.agenda
        WHERE fecha = @v_fecha AND hora = @v_hora;

        IF @v_id_agenda IS NULL
        BEGIN
            INSERT INTO reservaciones.agenda (fecha, hora) VALUES (@v_fecha, @v_hora);
            SET @v_id_agenda = SCOPE_IDENTITY();
        END

        INSERT INTO reservaciones.reservacion (id_cliente, id_agenda, num_personas, estado)
        VALUES (@v_yo_cliente, @v_id_agenda, @p_num_personas, 'confirmada');
        SET @v_id_reservacion = SCOPE_IDENTITY();

        -- Si la reservación no quedó ligada a la agenda, se deshace todo
        IF NOT EXISTS (SELECT * FROM reservaciones.vw_reservaciones
                       WHERE id_reservacion = @v_id_reservacion
                         AND fecha = @v_fecha AND hora = @v_hora)
        BEGIN
            ROLLBACK;
            RAISERROR('No se pudo registrar la reservación en la agenda.', 16, 1);
            RETURN;
        END
    COMMIT;

    SELECT @v_id_reservacion AS id_reservacion;
END;
GO

-- El cliente cancela una reservación suya
CREATE OR ALTER PROCEDURE reservaciones.sp_cancelar_reservacion
    @p_id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM reservaciones.reservacion
                   WHERE id_reservacion = @p_id_reservacion
                     AND id_cliente = @v_yo_cliente
                     AND estado IN ('pendiente', 'confirmada'))
    BEGIN
        RAISERROR('No tienes una reservación activa con ese número.', 16, 1);
        RETURN;
    END

    UPDATE reservaciones.reservacion SET estado = 'cancelada'
    WHERE id_reservacion = @p_id_reservacion;
END;
GO

-- Reservaciones del cliente que llama
CREATE OR ALTER PROCEDURE reservaciones.sp_mis_reservaciones
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT R.id_reservacion, R.fecha_hora, R.num_personas, R.estado
    FROM reservaciones.vw_reservaciones AS R
    WHERE R.id_cliente = @v_yo_cliente
    ORDER BY R.fecha_hora DESC;
END;
GO

-- Datos del cliente que llama
CREATE OR ALTER PROCEDURE reservaciones.sp_mis_datos
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT nombre, apellido, telefono, email, rfc, razon_social, regimen_fiscal, cp_fiscal
    FROM reservaciones.cliente
    WHERE id_cliente = @v_yo_cliente;
END;
GO

-- El cliente actualiza su contacto y datos fiscales
CREATE OR ALTER PROCEDURE reservaciones.sp_actualizar_mis_datos
    @p_telefono VARCHAR(15),
    @p_email VARCHAR(100),
    @p_rfc VARCHAR(13),
    @p_razon_social VARCHAR(150),
    @p_regimen_fiscal VARCHAR(3),
    @p_cp_fiscal CHAR(5)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM reservaciones.cliente
               WHERE email = @p_email AND id_cliente <> @v_yo_cliente)
    BEGIN
        RAISERROR('Ese correo ya lo usa otro cliente.', 16, 1);
        RETURN;
    END

    UPDATE reservaciones.cliente
    SET telefono = @p_telefono,
        email = @p_email,
        rfc = @p_rfc,
        razon_social = @p_razon_social,
        regimen_fiscal = @p_regimen_fiscal,
        cp_fiscal = @p_cp_fiscal
    WHERE id_cliente = @v_yo_cliente;
END;
GO

-- ============================================================
-- personal
-- ============================================================

-- El gerente da de alta o actualiza un mesero (si cambia el sueldo queda en el historial)
CREATE OR ALTER PROCEDURE personal.sp_guardar_mesero
    @p_id_mesero INT,
    @p_nombre VARCHAR(50),
    @p_apellido VARCHAR(50),
    @p_zona VARCHAR(10),
    @p_sueldo DECIMAL(10,2),
    @p_activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    DECLARE @v_sueldo_anterior DECIMAL(10,2);

    IF @p_sueldo < 0
    BEGIN
        RAISERROR('El sueldo no puede ser negativo.', 16, 1);
        RETURN;
    END

    -- Mesero nuevo
    IF @p_id_mesero IS NULL
    BEGIN
        INSERT INTO personal.mesero (nombre, apellido, zona, sueldo, activo)
        VALUES (@p_nombre, @p_apellido, @p_zona, @p_sueldo, @p_activo);
        SELECT SCOPE_IDENTITY() AS id_mesero;
        RETURN;
    END

    SELECT @v_sueldo_anterior = sueldo FROM personal.mesero WHERE id_mesero = @p_id_mesero;
    IF @v_sueldo_anterior IS NULL
    BEGIN
        RAISERROR('El mesero no existe.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        UPDATE personal.mesero
        SET nombre = @p_nombre,
            apellido = @p_apellido,
            zona = @p_zona,
            sueldo = @p_sueldo,
            activo = @p_activo
        WHERE id_mesero = @p_id_mesero;

        IF @v_sueldo_anterior <> @p_sueldo
            INSERT INTO personal.historial_sueldo (id_mesero, sueldo_anterior, sueldo_nuevo)
            VALUES (@p_id_mesero, @v_sueldo_anterior, @p_sueldo);
    COMMIT;

    SELECT @p_id_mesero AS id_mesero;
END;
GO

-- El gerente registra la asistencia de un mesero en un día
CREATE OR ALTER PROCEDURE personal.sp_registrar_asistencia
    @p_id_mesero INT,
    @p_fecha DATE,
    @p_tipo VARCHAR(10),
    @p_motivo VARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF @p_tipo NOT IN ('asistio', 'falta', 'retardo', 'permiso')
    BEGIN
        RAISERROR('Tipo de asistencia no válido.', 16, 1);
        RETURN;
    END

    IF EXISTS (SELECT * FROM personal.asistencia WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha)
    BEGIN
        UPDATE personal.asistencia
        SET tipo = @p_tipo,
            motivo = @p_motivo,
            estado_permiso = NULL
        WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha;

        -- Si el gerente lo marca como permiso, queda aprobado
        IF @p_tipo = 'permiso'
            UPDATE personal.asistencia SET estado_permiso = 'aprobado'
            WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha;
    END
    ELSE
    BEGIN
        INSERT INTO personal.asistencia (id_mesero, fecha, tipo, motivo)
        VALUES (@p_id_mesero, @p_fecha, @p_tipo, @p_motivo);

        IF @p_tipo = 'permiso'
            UPDATE personal.asistencia SET estado_permiso = 'aprobado'
            WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha;
    END
END;
GO

-- El mesero pide permiso para faltar un día
CREATE OR ALTER PROCEDURE personal.sp_solicitar_permiso
    @p_fecha DATE,
    @p_motivo VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo un mesero puede hacer esto.', 16, 1);
        RETURN;
    END
    IF @p_fecha < CAST(GETDATE() AS DATE)
    BEGIN
        RAISERROR('El permiso tiene que ser para hoy o un día futuro.', 16, 1);
        RETURN;
    END
    IF @p_motivo IS NULL OR @p_motivo = ''
    BEGIN
        RAISERROR('Escribe el motivo del permiso.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM personal.asistencia WHERE id_mesero = @v_yo_mesero AND fecha = @p_fecha)
    BEGIN
        RAISERROR('Ya tienes un registro para ese día.', 16, 1);
        RETURN;
    END

    INSERT INTO personal.asistencia (id_mesero, fecha, tipo, motivo, estado_permiso)
    VALUES (@v_yo_mesero, @p_fecha, 'permiso', @p_motivo, 'pendiente');
END;
GO

-- Permisos que ha pedido el mesero que llama
CREATE OR ALTER PROCEDURE personal.sp_mis_permisos
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo un mesero puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT fecha, motivo, estado_permiso
    FROM personal.asistencia
    WHERE id_mesero = @v_yo_mesero AND tipo = 'permiso'
    ORDER BY fecha DESC;
END;
GO

-- El gerente aprueba o rechaza un permiso
CREATE OR ALTER PROCEDURE personal.sp_resolver_permiso
    @p_id_asistencia INT,
    @p_aprobar BIT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM personal.asistencia
                   WHERE id_asistencia = @p_id_asistencia AND estado_permiso = 'pendiente')
    BEGIN
        RAISERROR('Ese permiso ya no está pendiente.', 16, 1);
        RETURN;
    END

    IF @p_aprobar = 1
        UPDATE personal.asistencia SET estado_permiso = 'aprobado'
        WHERE id_asistencia = @p_id_asistencia;
    ELSE
        UPDATE personal.asistencia SET estado_permiso = 'rechazado'
        WHERE id_asistencia = @p_id_asistencia;
END;
GO

-- ============================================================
-- menu
-- ============================================================

-- Crea un menú nuevo en borrador
CREATE OR ALTER PROCEDURE menu.sp_crear_menu
    @p_nombre VARCHAR(60)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    INSERT INTO menu.menu (nombre, estado) VALUES (@p_nombre, 'borrador');
    SELECT SCOPE_IDENTITY() AS id_menu;
END;
GO

-- El gerente aprueba o desaprueba un menú (solo los aprobados los ve el cliente)
CREATE OR ALTER PROCEDURE menu.sp_resolver_menu
    @p_id_menu INT,
    @p_aprobar BIT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM menu.menu WHERE id_menu = @p_id_menu)
    BEGIN
        RAISERROR('El menú no existe.', 16, 1);
        RETURN;
    END

    IF @p_aprobar = 1
        UPDATE menu.menu
        SET estado = 'aprobado', vigente_desde = CAST(GETDATE() AS DATE)
        WHERE id_menu = @p_id_menu;
    ELSE
        UPDATE menu.menu
        SET estado = 'rechazado', vigente_desde = NULL
        WHERE id_menu = @p_id_menu;
END;
GO

-- El gerente da de alta o actualiza un platillo (si cambia el precio queda en el historial)
CREATE OR ALTER PROCEDURE menu.sp_guardar_platillo
    @p_id_platillo INT,
    @p_id_menu INT,
    @p_categoria VARCHAR(50),
    @p_nombre VARCHAR(100),
    @p_descripcion VARCHAR(MAX),
    @p_precio DECIMAL(10,2),
    @p_activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    DECLARE @v_precio_anterior DECIMAL(10,2);

    IF @p_precio IS NULL OR @p_precio <= 0
    BEGIN
        RAISERROR('El precio debe ser mayor a cero.', 16, 1);
        RETURN;
    END

    -- Platillo nuevo
    IF @p_id_platillo IS NULL
    BEGIN
        INSERT INTO menu.platillo (id_menu, categoria, nombre, descripcion, precio, activo)
        VALUES (@p_id_menu, @p_categoria, @p_nombre, @p_descripcion, @p_precio, @p_activo);
        SELECT SCOPE_IDENTITY() AS id_platillo;
        RETURN;
    END

    SELECT @v_precio_anterior = precio FROM menu.platillo WHERE id_platillo = @p_id_platillo;
    IF @v_precio_anterior IS NULL
    BEGIN
        RAISERROR('El platillo no existe.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        UPDATE menu.platillo
        SET id_menu = @p_id_menu,
            categoria = @p_categoria,
            nombre = @p_nombre,
            descripcion = @p_descripcion,
            precio = @p_precio,
            activo = @p_activo
        WHERE id_platillo = @p_id_platillo;

        IF @v_precio_anterior <> @p_precio
            INSERT INTO menu.historial_precio (id_platillo, precio_anterior, precio_nuevo)
            VALUES (@p_id_platillo, @v_precio_anterior, @p_precio);
    COMMIT;

    SELECT @p_id_platillo AS id_platillo;
END;
GO

-- ============================================================
-- corte de caja
-- ============================================================

-- El gerente cierra la caja: las cuentas cobradas sin corte quedan ligadas a este corte
CREATE OR ALTER PROCEDURE pedidos.sp_corte_caja
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? El USER de la base se llama igual que su LOGIN,
    -- y ese nombre está en login_sql del gerente, del mesero o del cliente.
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_yo_mesero = id_mesero FROM personal.mesero WHERE login_sql = USER_NAME() AND activo = 1;
    SELECT @v_yo_cliente = id_cliente FROM reservaciones.cliente WHERE login_sql = USER_NAME();
    SELECT @v_yo_gerente = id_gerente FROM personal.gerente WHERE login_sql = USER_NAME();
    IF @v_yo_mesero IS NOT NULL SET @v_rol = 'mesero';
    IF @v_yo_cliente IS NOT NULL SET @v_rol = 'cliente';
    IF @v_yo_gerente IS NOT NULL SET @v_rol = 'gerente';
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    DECLARE @v_num INT, @v_corte INT;

    IF EXISTS (SELECT * FROM pedidos.corte_caja
               WHERE CAST(cerrado_en AS DATE) = CAST(GETDATE() AS DATE))
    BEGIN
        RAISERROR('Ya se hizo el corte de caja de hoy.', 16, 1);
        RETURN;
    END

    SELECT @v_num = COUNT(*) FROM pedidos.cuenta WHERE id_corte IS NULL;
    IF @v_num = 0
    BEGIN
        RAISERROR('No hay cuentas cobradas pendientes de corte.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        INSERT INTO pedidos.corte_caja (id_gerente) VALUES (@v_yo_gerente);
        SET @v_corte = SCOPE_IDENTITY();

        -- Las cuentas cobradas sin corte quedan dentro de este corte
        UPDATE pedidos.cuenta SET id_corte = @v_corte WHERE id_corte IS NULL;

        -- Si alguien cobró mientras se hacía el corte, ya no cuadra: se deshace
        IF (SELECT COUNT(*) FROM pedidos.cuenta WHERE id_corte = @v_corte) <> @v_num
        BEGIN
            ROLLBACK;
            RAISERROR('Se cobró una cuenta mientras se hacía el corte. Inténtalo de nuevo.', 16, 1);
            RETURN;
        END
    COMMIT;

    -- Los totales del corte se suman de sus cuentas (vista pedidos.vw_cortes)
    SELECT * FROM pedidos.vw_cortes WHERE id_corte = @v_corte;
END;
GO

