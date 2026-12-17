-- ============================================================
-- RESTAURANTE LAS CAMELIAS
-- 01. Base de datos, esquemas y tablas
-- ------------------------------------------------------------
-- Ejecutar conectado como administrador (Windows Authentication o sa).
-- OJO: si la base ya existe, este script la BORRA y la vuelve a crear.
--
-- El modelo no tiene ciclos (es un árbol): entre dos tablas solo hay
-- un camino de relaciones, así ningún dato se puede sacar por dos rutas.
-- Los montos y totales no se guardan: los calculan las vistas (03).
-- ============================================================

USE master;
GO

IF EXISTS (SELECT * FROM sys.databases WHERE name = 'RestauranteLasCamelias')
BEGIN
    -- Saca a todos los que estén conectados para poder borrarla
    ALTER DATABASE RestauranteLasCamelias SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE RestauranteLasCamelias;
END
GO

CREATE DATABASE RestauranteLasCamelias;
GO

USE RestauranteLasCamelias;
GO

-- ------------------------------------------------------------
-- ESQUEMAS
-- ------------------------------------------------------------
CREATE SCHEMA seguridad AUTHORIZATION dbo;      -- bitácora del administrador
GO
CREATE SCHEMA personal AUTHORIZATION dbo;       -- gerente, meseros, asistencias, sueldos
GO
CREATE SCHEMA menu AUTHORIZATION dbo;           -- menús, platillos, historial de precios
GO
CREATE SCHEMA reservaciones AUTHORIZATION dbo;  -- clientes, mesas, reservaciones
GO
CREATE SCHEMA pedidos AUTHORIZATION dbo;        -- órdenes, cuentas, pagos, facturas, cortes
GO

-- ============================================================
-- ESQUEMA personal
-- ============================================================

-- login_sql: nombre del LOGIN de SQL Server con el que entra (NULL si todavía no tiene)
CREATE TABLE personal.gerente
(
    id_gerente  INT           NOT NULL IDENTITY,
    nombre      VARCHAR(50)   NOT NULL,
    apellido    VARCHAR(50)   NOT NULL,
    sucursal    VARCHAR(50)   NOT NULL,
    sueldo      DECIMAL(10,2) NOT NULL,
    login_sql   VARCHAR(50)   NULL,
    CONSTRAINT PK_gerente PRIMARY KEY (id_gerente),
    CONSTRAINT CHK_gerente_sueldo CHECK (sueldo >= 0)
);

-- La zona es un atributo (igual que en mesa): el mesero atiende las mesas de su zona
CREATE TABLE personal.mesero
(
    id_mesero  INT           NOT NULL IDENTITY,
    nombre     VARCHAR(50)   NOT NULL,
    apellido   VARCHAR(50)   NOT NULL,
    zona       VARCHAR(10)   NOT NULL,
    sueldo     DECIMAL(10,2) NOT NULL,
    activo     BIT           NOT NULL CONSTRAINT DFT_mesero_activo DEFAULT (1),
    login_sql  VARCHAR(50)   NULL,
    CONSTRAINT PK_mesero PRIMARY KEY (id_mesero),
    CONSTRAINT CHK_mesero_zona CHECK (zona IN ('1', '2', '3', '4', 'Terraza')),
    CONSTRAINT CHK_mesero_sueldo CHECK (sueldo >= 0)
);

-- Un registro por mesero por día: asistió, falta, retardo o permiso
CREATE TABLE personal.asistencia
(
    id_asistencia   INT          NOT NULL IDENTITY,
    id_mesero       INT          NOT NULL,
    fecha           DATE         NOT NULL,
    tipo            VARCHAR(10)  NOT NULL,
    motivo          VARCHAR(200) NULL,
    estado_permiso  VARCHAR(10)  NULL,      -- solo cuando tipo = 'permiso'
    CONSTRAINT PK_asistencia PRIMARY KEY (id_asistencia),
    CONSTRAINT FK_asistencia_mesero FOREIGN KEY (id_mesero) REFERENCES personal.mesero (id_mesero),
    CONSTRAINT UQ_asistencia_mesero_fecha UNIQUE (id_mesero, fecha),
    CONSTRAINT CHK_asistencia_tipo CHECK (tipo IN ('asistio', 'falta', 'retardo', 'permiso')),
    CONSTRAINT CHK_asistencia_estado CHECK (estado_permiso IN ('pendiente', 'aprobado', 'rechazado'))
);

CREATE TABLE personal.historial_sueldo
(
    id_hist_sueldo   INT           NOT NULL IDENTITY,
    id_mesero        INT           NOT NULL,
    sueldo_anterior  DECIMAL(10,2) NOT NULL,
    sueldo_nuevo     DECIMAL(10,2) NOT NULL,
    fecha            DATETIME      NOT NULL CONSTRAINT DFT_hist_sueldo_fecha DEFAULT (GETDATE()),
    CONSTRAINT PK_historial_sueldo PRIMARY KEY (id_hist_sueldo),
    CONSTRAINT FK_hist_sueldo_mesero FOREIGN KEY (id_mesero) REFERENCES personal.mesero (id_mesero)
);

-- ============================================================
-- ESQUEMA menu
-- ============================================================

CREATE TABLE menu.menu
(
    id_menu        INT         NOT NULL IDENTITY,
    nombre         VARCHAR(60) NOT NULL,
    estado         VARCHAR(10) NOT NULL CONSTRAINT DFT_menu_estado DEFAULT ('borrador'),
    vigente_desde  DATE        NULL,       -- se llena al aprobarlo
    CONSTRAINT PK_menu PRIMARY KEY (id_menu),
    CONSTRAINT CHK_menu_estado CHECK (estado IN ('borrador', 'aprobado', 'rechazado'))
);

CREATE TABLE menu.platillo
(
    id_platillo  INT           NOT NULL IDENTITY,
    id_menu      INT           NOT NULL,
    categoria    VARCHAR(50)   NOT NULL,
    nombre       VARCHAR(100)  NOT NULL,
    descripcion  VARCHAR(MAX)  NULL,
    precio       DECIMAL(10,2) NOT NULL,
    activo       BIT           NOT NULL CONSTRAINT DFT_platillo_activo DEFAULT (1),
    CONSTRAINT PK_platillo PRIMARY KEY (id_platillo),
    CONSTRAINT FK_platillo_menu FOREIGN KEY (id_menu) REFERENCES menu.menu (id_menu),
    CONSTRAINT CHK_platillo_precio CHECK (precio > 0)
);

CREATE TABLE menu.historial_precio
(
    id_hist_precio   INT           NOT NULL IDENTITY,
    id_platillo      INT           NOT NULL,
    precio_anterior  DECIMAL(10,2) NOT NULL,
    precio_nuevo     DECIMAL(10,2) NOT NULL,
    fecha            DATETIME      NOT NULL CONSTRAINT DFT_hist_precio_fecha DEFAULT (GETDATE()),
    CONSTRAINT PK_historial_precio PRIMARY KEY (id_hist_precio),
    CONSTRAINT FK_hist_precio_platillo FOREIGN KEY (id_platillo) REFERENCES menu.platillo (id_platillo)
);

-- ============================================================
-- ESQUEMA reservaciones
-- ============================================================

CREATE TABLE reservaciones.cliente
(
    id_cliente      INT          NOT NULL IDENTITY,
    nombre          VARCHAR(50)  NOT NULL,
    apellido        VARCHAR(50)  NOT NULL,
    telefono        VARCHAR(15)  NULL,
    email           VARCHAR(100) NOT NULL,
    rfc             VARCHAR(13)  NULL,     -- datos fiscales, solo para factura
    razon_social    VARCHAR(150) NULL,
    regimen_fiscal  VARCHAR(3)   NULL,
    cp_fiscal       CHAR(5)      NULL,
    login_sql       VARCHAR(50)  NULL,
    CONSTRAINT PK_cliente PRIMARY KEY (id_cliente),
    CONSTRAINT UQ_cliente_email UNIQUE (email)
);

-- Si la mesa está libre u ocupada no se guarda: lo calcula la vista vw_estado_mesas
CREATE TABLE reservaciones.mesa
(
    id_mesa      INT         NOT NULL IDENTITY,
    numero_mesa  INT         NOT NULL,
    zona         VARCHAR(10) NOT NULL,
    capacidad    INT         NOT NULL,
    CONSTRAINT PK_mesa PRIMARY KEY (id_mesa),
    CONSTRAINT UQ_mesa_numero UNIQUE (numero_mesa),
    CONSTRAINT CHK_mesa_zona CHECK (zona IN ('1', '2', '3', '4', 'Terraza')),
    CONSTRAINT CHK_mesa_capacidad CHECK (capacidad > 0)
);

-- Agenda: cada fecha y hora en que hay reservaciones. Aquí quedan registradas todas.
CREATE TABLE reservaciones.agenda
(
    id_agenda  INT      NOT NULL IDENTITY,
    fecha      DATE     NOT NULL,
    hora       TIME(0)  NOT NULL,
    CONSTRAINT PK_agenda PRIMARY KEY (id_agenda),
    CONSTRAINT UQ_agenda_fecha_hora UNIQUE (fecha, hora)
);

-- La reservación aparta personas en una fecha y hora de la agenda; la mesa se elige cuando el cliente llega
CREATE TABLE reservaciones.reservacion
(
    id_reservacion  INT         NOT NULL IDENTITY,
    id_cliente      INT         NOT NULL,
    id_agenda       INT         NOT NULL,
    num_personas    INT         NOT NULL,
    estado          VARCHAR(10) NOT NULL CONSTRAINT DFT_reservacion_estado DEFAULT ('confirmada'),
    creada          DATETIME    NOT NULL CONSTRAINT DFT_reservacion_creada DEFAULT (GETDATE()),
    CONSTRAINT PK_reservacion PRIMARY KEY (id_reservacion),
    CONSTRAINT FK_reservacion_cliente FOREIGN KEY (id_cliente) REFERENCES reservaciones.cliente (id_cliente),
    CONSTRAINT FK_reservacion_agenda FOREIGN KEY (id_agenda) REFERENCES reservaciones.agenda (id_agenda),
    CONSTRAINT CHK_reservacion_personas CHECK (num_personas > 0),
    CONSTRAINT CHK_reservacion_estado CHECK (estado IN ('pendiente', 'confirmada', 'cancelada', 'cumplida'))
);

-- ============================================================
-- ESQUEMA pedidos
-- ============================================================

CREATE TABLE pedidos.forma_pago
(
    id_forma_pago  INT         NOT NULL IDENTITY,
    descripcion    VARCHAR(50) NOT NULL,
    CONSTRAINT PK_forma_pago PRIMARY KEY (id_forma_pago)
);

-- Los totales del corte NO se guardan: se suman de sus cuentas (vista pedidos.vw_cortes)
CREATE TABLE pedidos.corte_caja
(
    id_corte    INT      NOT NULL IDENTITY,
    id_gerente  INT      NOT NULL,
    cerrado_en  DATETIME NOT NULL CONSTRAINT DFT_corte_cerrado DEFAULT (GETDATE()),
    CONSTRAINT PK_corte_caja PRIMARY KEY (id_corte),
    CONSTRAINT FK_corte_gerente FOREIGN KEY (id_gerente) REFERENCES personal.gerente (id_gerente)
);

CREATE TABLE pedidos.orden
(
    id_orden      INT         NOT NULL IDENTITY,
    id_mesa       INT         NOT NULL,
    id_mesero     INT         NOT NULL,
    id_cliente    INT         NULL,        -- solo si el cliente se identificó
    num_personas  INT         NOT NULL,
    origen        VARCHAR(10) NOT NULL,
    estado        VARCHAR(10) NOT NULL CONSTRAINT DFT_orden_estado DEFAULT ('abierta'),
    fecha         DATETIME    NOT NULL CONSTRAINT DFT_orden_fecha DEFAULT (GETDATE()),
    CONSTRAINT PK_orden PRIMARY KEY (id_orden),
    CONSTRAINT FK_orden_mesa FOREIGN KEY (id_mesa) REFERENCES reservaciones.mesa (id_mesa),
    CONSTRAINT FK_orden_mesero FOREIGN KEY (id_mesero) REFERENCES personal.mesero (id_mesero),
    CONSTRAINT FK_orden_cliente FOREIGN KEY (id_cliente) REFERENCES reservaciones.cliente (id_cliente),
    CONSTRAINT CHK_orden_personas CHECK (num_personas > 0),
    CONSTRAINT CHK_orden_origen CHECK (origen IN ('mesero', 'cliente')),
    CONSTRAINT CHK_orden_estado CHECK (estado IN ('abierta', 'pagada', 'cancelada'))
);

-- Relación N:N "Contiene" entre orden y platillo: se convierte en tabla con dos llaves foráneas
-- (id_orden, id_platillo) que juntas forman la llave primaria.
-- precio_unitario guarda el precio del momento: si el gerente cambia un precio, las cuentas viejas no cambian
CREATE TABLE pedidos.contiene
(
    id_orden         INT           NOT NULL,
    id_platillo      INT           NOT NULL,
    cantidad         INT           NOT NULL,
    precio_unitario  DECIMAL(10,2) NOT NULL,
    CONSTRAINT PK_contiene PRIMARY KEY (id_orden, id_platillo),
    CONSTRAINT FK_contiene_orden FOREIGN KEY (id_orden) REFERENCES pedidos.orden (id_orden),
    CONSTRAINT FK_contiene_platillo FOREIGN KEY (id_platillo) REFERENCES menu.platillo (id_platillo),
    CONSTRAINT CHK_contiene_cantidad CHECK (cantidad > 0)
);

-- Subtotal, descuento, propina y total NO se guardan: salen del detalle de la orden
-- y de los porcentajes (vista pedidos.vw_cuentas). El folio del recibo es 'R-' + id_cuenta.
CREATE TABLE pedidos.cuenta
(
    id_cuenta        INT      NOT NULL IDENTITY,
    id_orden         INT      NOT NULL,
    descuento_pct    INT      NOT NULL,
    propina_pct      INT      NOT NULL,
    fecha            DATETIME NOT NULL CONSTRAINT DFT_cuenta_fecha DEFAULT (GETDATE()),
    id_corte         INT      NULL,   -- se llena cuando el gerente hace el corte de caja
    visto_cliente    BIT      NOT NULL CONSTRAINT DFT_cuenta_visto DEFAULT (0),  -- 0 = el cliente aún no ve la notificación de su recibo
    CONSTRAINT PK_cuenta PRIMARY KEY (id_cuenta),
    CONSTRAINT UQ_cuenta_orden UNIQUE (id_orden),
    CONSTRAINT FK_cuenta_orden FOREIGN KEY (id_orden) REFERENCES pedidos.orden (id_orden),
    CONSTRAINT FK_cuenta_corte FOREIGN KEY (id_corte) REFERENCES pedidos.corte_caja (id_corte),
    CONSTRAINT CHK_cuenta_descuento CHECK (descuento_pct BETWEEN 0 AND 10),
    CONSTRAINT CHK_cuenta_propina CHECK (propina_pct BETWEEN 0 AND 25)
);

-- Un pago por cuenta. El monto y la fecha son los de la cuenta, por eso no se repiten aquí.
CREATE TABLE pedidos.pago
(
    id_pago        INT           NOT NULL IDENTITY,
    id_cuenta      INT           NOT NULL,
    id_forma_pago  INT           NOT NULL,
    recibido       DECIMAL(10,2) NULL,     -- solo efectivo (el cambio = recibido - total)
    ultimos4       CHAR(4)       NULL,     -- solo tarjeta; nunca se guarda el número completo
    CONSTRAINT PK_pago PRIMARY KEY (id_pago),
    CONSTRAINT UQ_pago_cuenta UNIQUE (id_cuenta),
    CONSTRAINT FK_pago_cuenta FOREIGN KEY (id_cuenta) REFERENCES pedidos.cuenta (id_cuenta),
    CONSTRAINT FK_pago_forma FOREIGN KEY (id_forma_pago) REFERENCES pedidos.forma_pago (id_forma_pago)
);

-- Toda cuenta ya es su recibo (folio R-id_cuenta). Aquí solo se guardan las facturas:
-- RFC y razón social se leen del cliente de la orden; el folio es 'F-' + id_cuenta.
CREATE TABLE pedidos.factura
(
    id_factura  INT        NOT NULL IDENTITY,
    id_cuenta   INT        NOT NULL,
    uso_cfdi    VARCHAR(4) NOT NULL,
    fecha       DATETIME   NOT NULL CONSTRAINT DFT_factura_fecha DEFAULT (GETDATE()),
    CONSTRAINT PK_factura PRIMARY KEY (id_factura),
    CONSTRAINT UQ_factura_cuenta UNIQUE (id_cuenta),
    CONSTRAINT FK_factura_cuenta FOREIGN KEY (id_cuenta) REFERENCES pedidos.cuenta (id_cuenta)
);

-- ============================================================
-- ESQUEMA seguridad
-- ============================================================

-- Lo que hace el administrador (crear usuarios, respaldar, restaurar...).
-- El administrador entra como sysadmin, por eso no está en ninguna tabla de personas.
CREATE TABLE seguridad.bitacora_admin
(
    id_bitacora    INT          NOT NULL IDENTITY,
    accion         VARCHAR(20)  NOT NULL,
    detalle        VARCHAR(500) NOT NULL,
    ejecutado_por  VARCHAR(50)  NOT NULL,
    fecha          DATETIME     NOT NULL CONSTRAINT DFT_bitacora_fecha DEFAULT (GETDATE()),
    CONSTRAINT PK_bitacora_admin PRIMARY KEY (id_bitacora)
);
GO

-- ------------------------------------------------------------
-- ÍNDICES (para las búsquedas más frecuentes)
-- ------------------------------------------------------------
CREATE NONCLUSTERED INDEX idx_nc_orden_mesa     ON pedidos.orden (id_mesa);
CREATE NONCLUSTERED INDEX idx_nc_orden_mesero   ON pedidos.orden (id_mesero);
CREATE NONCLUSTERED INDEX idx_nc_cuenta_corte   ON pedidos.cuenta (id_corte);
CREATE NONCLUSTERED INDEX idx_nc_reserv_agenda  ON reservaciones.reservacion (id_agenda);
CREATE NONCLUSTERED INDEX idx_nc_platillo_menu  ON menu.platillo (id_menu);
CREATE NONCLUSTERED INDEX idx_nc_mesero_login   ON personal.mesero (login_sql);
CREATE NONCLUSTERED INDEX idx_nc_cliente_login  ON reservaciones.cliente (login_sql);
GO
