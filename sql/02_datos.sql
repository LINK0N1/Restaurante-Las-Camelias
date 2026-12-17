-- ============================================================
-- RESTAURANTE LAS CAMELIAS
-- 02. Datos de prueba
-- ------------------------------------------------------------
-- Las fechas van en formato 'AAAAMMDD hh:mm' para que SQL Server
-- las lea igual sin importar si está en español o en inglés.
-- ============================================================

USE RestauranteLasCamelias;
GO

-- ------------------------------------------------------------
-- personal
-- ------------------------------------------------------------
-- login_sql = nombre del LOGIN de SQL Server que se crea en 05_usuarios.sql
INSERT INTO personal.gerente (nombre, apellido, sucursal, sueldo, login_sql) VALUES
('Rosa', 'Hernández', 'Matriz', 28000.00, 'gerente');

INSERT INTO personal.mesero (nombre, apellido, zona, sueldo, login_sql) VALUES
('Leo',    'Flores',  '3',       9500.00, 'leo'),
('Amaury', 'Tristan', 'Terraza', 9800.00, 'amaury'),
('Gigi',   'Normica', '2',       9500.00, 'gigi'),
('Lupita', 'Tiktok',  '4',       9200.00, 'lupita'),
('Lionel', 'Messi',   '1',       9500.00, 'lionel');

-- Asistencias de la semana (para los reportes de faltas y permisos)
INSERT INTO personal.asistencia (id_mesero, fecha, tipo, motivo, estado_permiso) VALUES
(1, '20261201', 'asistio', NULL, NULL),
(2, '20261201', 'asistio', NULL, NULL),
(3, '20261201', 'retardo', 'Llegó 25 minutos tarde', NULL),
(4, '20261201', 'asistio', NULL, NULL),
(5, '20261201', 'asistio', NULL, NULL),
(1, '20261202', 'asistio', NULL, NULL),
(2, '20261202', 'falta',   'No avisó', NULL),
(3, '20261202', 'asistio', NULL, NULL),
(4, '20261202', 'permiso', 'Cita médica', 'aprobado'),
(5, '20261202', 'asistio', NULL, NULL),
(1, '20261203', 'falta',   'Enfermedad', NULL),
(2, '20261203', 'asistio', NULL, NULL),
(3, '20261203', 'asistio', NULL, NULL),
(4, '20261203', 'asistio', NULL, NULL),
(5, '20261203', 'retardo', 'Tráfico', NULL),
(3, '20261220', 'permiso', 'Graduación de mi hermana', 'pendiente');

-- ------------------------------------------------------------
-- menu
-- ------------------------------------------------------------
INSERT INTO menu.menu (nombre, estado, vigente_desde) VALUES
('Menú Principal', 'aprobado', '20261101'),
('Menú Navideño',  'borrador', NULL);       -- pendiente de que el gerente lo apruebe

INSERT INTO menu.platillo (id_menu, categoria, nombre, descripcion, precio) VALUES
-- Entradas & Botanas
(1, 'Entradas & Botanas', 'Tequeños de Queso Gouda (6 pzas)', 'Deditos crujientes rellenos de queso gouda fundido, acompañados de salsa artesanal de mermelada de tomate y chile serrano.', 110.00),
(1, 'Entradas & Botanas', 'Nachos Supremos', 'Totopos de maíz bañados en queso cheddar, frijoles refritos, pico de gallo, guacamole, crema y carne asada o pollo a la parrilla.', 165.00),
(1, 'Entradas & Botanas', 'Alitas de Pollo (8 pzas)', 'Crujientes al estilo buffalo, BBQ ahumada o mango habanero. Servidas con bastones de apio, zanahoria y aderezo ranch.', 145.00),
(1, 'Entradas & Botanas', 'Ensalada César con Pollo', 'Mezcla de lechugas frescas, pechuga a la plancha, crutones horneados al ajo, queso parmesano y aderezo César de la casa.', 135.00),
-- Platos Fuertes
(1, 'Platos Fuertes', 'Tacos Gobernador (3 pzas)', 'Tortilla de maíz doradita con queso fundido, camarones sofritos con mantequilla, pimiento morrón, cebolla y un toque de chile poblano.', 165.00),
(1, 'Platos Fuertes', 'Tacos de Costilla en Salsa Verde (4 pzas)', 'Tacos de costilla de res deshebrada cocinada a fuego lento, con salsa verde tatemada, cebolla morada curtida y cilantro fresco.', 150.00),
(1, 'Platos Fuertes', 'Volcanes de Arrachera (3 pzas)', 'Tostadas de maíz crujientes con costra de queso asadero, jugosa arrachera marinada, guacamole y frijoles de la olla.', 180.00),
(1, 'Platos Fuertes', 'Pizza Artesanal Margherita (Mediana)', 'Base crujiente de masa madre, salsa de tomate natural, rodajas de mozzarella fresco, hojas de albahaca y un chorrito de aceite de oliva extra virgen.', 170.00),
(1, 'Platos Fuertes', 'Pizza Pepperoni & Champiñones (Mediana)', 'Generosa capa de queso mozzarella, rodajas de pepperoni americano y champiñones frescos salteados al ajillo.', 195.00),
(1, 'Platos Fuertes', 'Spaghetti a la Bolognese', 'Pasta spaghetti al dente bañada en una clásica salsa de carne de res estofada al vino tinto con tomate y hierbas italianas.', 165.00),
(1, 'Platos Fuertes', 'Lasagna Tradicional de Carne', 'Capas de pasta fresca horneadas con salsa boloñesa, bechamel cremosa y gratinadas con una mezcla de quesos italianos.', 185.00),
(1, 'Platos Fuertes', 'Pollo Kung Pao', 'Trocitos de pollo salteados al wok con cacahuates tostados, verduras mixtas, pimientos, chile de árbol seco y salsa agridulce.', 175.00),
(1, 'Platos Fuertes', 'Arroz frito estilo Yakimeshi (Con Pollo y Res)', 'Arroz frito al wok con zanahoria, calabacita, cebollín, huevo, trocitos de pollo, res y un toque de salsa de soya y ajonjolí.', 155.00),
(1, 'Platos Fuertes', 'Chow Mein de Camarón', 'Fideos fritos salteados con camarones, brócoli, col, zanahoria y brotes de bambú en una deliciosa salsa de soya y jengibre.', 185.00),
(1, 'Platos Fuertes', 'Milanesa de Res a la Napolitana', 'Fino filete de res empanizado y crujiente, cubierto con salsa de tomate pomodoro, jamón y queso mozzarella gratinado al horno.', 180.00),
(1, 'Platos Fuertes', 'Pechuga Cordon Bleu', 'Pechuga de pollo rellena de jamón y queso manchego, empanizada y bañada en una suave salsa cremosa de champiñones.', 175.00),
-- Bebidas
(1, 'Bebidas', 'Refrescos (355 ml)', 'Coca-Cola, Coca-Cola Sin Azúcar, Sprite, Manzanita.', 35.00),
(1, 'Bebidas', 'Aguas Frescas Naturales (500 ml)', 'Horchata, Jamaica o Limón con chía.', 40.00),
(1, 'Bebidas', 'Limonada / Naranjada (Mineral o Natural)', 'Limonada o Naranjada fresca.', 45.00),
(1, 'Bebidas', 'Cerveza Nacional (355 ml)', 'Corona Extra, Victoria, Pacifico, Modelo Especial.', 50.00),
(1, 'Bebidas', 'Café Americano', 'Café americano caliente.', 35.00),
(1, 'Bebidas', 'Espresso / Espresso Doble', 'Café espresso.', 45.00),
(1, 'Bebidas', 'Capuchino / Latte', 'Café capuchino o latte.', 55.00),
-- Menú Navideño (borrador: el cliente todavía no lo ve)
(2, 'Platos Fuertes', 'Bacalao a la Vizcaína', 'Bacalao desalado guisado con jitomate, aceitunas, alcaparras y chiles güeros.', 260.00),
(2, 'Platos Fuertes', 'Romeritos con Mole', 'Romeritos en mole poblano con tortitas de camarón y papas.', 210.00),
(2, 'Bebidas', 'Ponche de Frutas', 'Ponche caliente de tejocote, guayaba, caña y canela.', 45.00);

-- El Café Americano subió de precio el 1 de diciembre
INSERT INTO menu.historial_precio (id_platillo, precio_anterior, precio_nuevo, fecha) VALUES
(21, 30.00, 35.00, '20261201 09:00');

-- ------------------------------------------------------------
-- reservaciones
-- ------------------------------------------------------------
INSERT INTO reservaciones.cliente (nombre, apellido, telefono, email, rfc, razon_social, regimen_fiscal, cp_fiscal, login_sql) VALUES
('Ana',    'López',    '8112345678', 'ana.lopez@correo.com',    'LOPA900101AB1', 'Ana López Pérez', '612', '64000', 'ana'),
('Carlos', 'Martínez', '8187654321', 'carlos.mtz@correo.com',   NULL, NULL, NULL, NULL, 'carlos'),
('Sofía',  'Garza',    '8111122233', 'sofia.garza@correo.com',  NULL, NULL, NULL, NULL, 'sofia');

-- 20 mesas (id_mesa = número de mesa)
INSERT INTO reservaciones.mesa (numero_mesa, zona, capacidad) VALUES
(1, '1', 4),        (2, 'Terraza', 6),  (3, '1', 4),        (4, 'Terraza', 2),  (5, '2', 4),
(6, '1', 4),        (7, '2', 10),       (8, '2', 4),        (9, 'Terraza', 4),  (10, '1', 6),
(11, '3', 4),       (12, 'Terraza', 2), (13, '3', 6),       (14, '3', 4),       (15, 'Terraza', 2),
(16, '3', 4),       (17, '4', 4),       (18, '4', 4),       (19, '4', 4),       (20, '4', 4);

-- La mesa se elige cuando el cliente llega (por eso la reservación no tiene mesa)
-- Agenda: fechas y horas con reservaciones (id_agenda 1 a 4)
INSERT INTO reservaciones.agenda (fecha, hora) VALUES
('20261205', '15:30'),
('20261206', '21:00'),
('20261219', '20:00'),
('20261224', '21:00');

INSERT INTO reservaciones.reservacion (id_cliente, id_agenda, num_personas, estado, creada) VALUES
(1, 1, 4, 'cumplida',   '20261201 10:00'),
(3, 2, 2, 'cancelada',  '20261203 18:20'),
(2, 3, 6, 'confirmada', '20261207 11:00'),
(3, 4, 2, 'confirmada', '20261207 12:30');

-- ------------------------------------------------------------
-- pedidos
-- ------------------------------------------------------------
INSERT INTO pedidos.forma_pago (descripcion) VALUES ('Efectivo'), ('Tarjeta');   -- id 1 y 2

-- Ventas de días anteriores (todavía sin corte de caja)
SET IDENTITY_INSERT pedidos.orden ON;
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (1, 3, 5, NULL, 2, 'mesero', 'pagada', '20261205 14:10');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (2, 2, 2, 1, 4, 'cliente', 'pagada', '20261205 15:30');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (3, 5, 3, NULL, 3, 'mesero', 'pagada', '20261205 20:05');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (4, 13, 1, NULL, 5, 'mesero', 'pagada', '20261206 13:45');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (5, 17, 4, 2, 2, 'mesero', 'pagada', '20261206 14:20');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (6, 6, 5, NULL, 4, 'mesero', 'pagada', '20261206 19:40');
SET IDENTITY_INSERT pedidos.orden OFF;

INSERT INTO pedidos.contiene (id_orden, id_platillo, cantidad, precio_unitario) VALUES
(1, 8, 1, 170.00),
(1, 10, 1, 165.00),
(1, 17, 2, 35.00),
(2, 2, 1, 165.00),
(2, 5, 2, 165.00),
(2, 7, 1, 180.00),
(2, 20, 4, 50.00),
(3, 11, 1, 185.00),
(3, 12, 1, 175.00),
(3, 15, 1, 180.00),
(3, 18, 3, 40.00),
(4, 1, 2, 110.00),
(4, 3, 1, 145.00),
(4, 9, 2, 195.00),
(4, 20, 5, 50.00),
(5, 4, 1, 135.00),
(5, 16, 1, 175.00),
(5, 21, 1, 35.00),
(5, 23, 1, 55.00),
(6, 6, 2, 150.00),
(6, 13, 1, 155.00),
(6, 14, 1, 185.00),
(6, 19, 4, 45.00);

SET IDENTITY_INSERT pedidos.cuenta ON;
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, descuento_pct, propina_pct, fecha) VALUES (1, 1, 0, 10, '20261205 14:10');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, descuento_pct, propina_pct, fecha) VALUES (2, 2, 0, 15, '20261205 15:30');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, descuento_pct, propina_pct, fecha) VALUES (3, 3, 5, 10, '20261205 20:05');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, descuento_pct, propina_pct, fecha) VALUES (4, 4, 0, 10, '20261206 13:45');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, descuento_pct, propina_pct, fecha) VALUES (5, 5, 10, 15, '20261206 14:20');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, descuento_pct, propina_pct, fecha) VALUES (6, 6, 0, 20, '20261206 19:40');
SET IDENTITY_INSERT pedidos.cuenta OFF;

-- Las cuentas de ejemplo ya las vio el cliente (no salen como notificación nueva)
UPDATE pedidos.cuenta SET visto_cliente = 1;

INSERT INTO pedidos.pago (id_cuenta, id_forma_pago, recibido, ultimos4) VALUES
(1, 1, 500.00, NULL),
(2, 2, NULL, '5512'),
(3, 1, 700.00, NULL),
(4, 2, NULL, '0937'),
(5, 2, NULL, '5512'),
(6, 1, 1000.00, NULL);

-- Ana pidió factura de su consumo del 5 de diciembre (cuenta 2).
-- El RFC y la razón social se leen de su registro de cliente.
INSERT INTO pedidos.factura (id_cuenta, uso_cfdi, fecha) VALUES
(2, 'G03', '20261205 15:40');

-- Dos mesas ocupadas ahorita (órdenes abiertas de hoy)
SET IDENTITY_INSERT pedidos.orden ON;
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (7, 1, 5, NULL, 3, 'mesero', 'abierta', GETDATE());
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (8, 11, 1, NULL, 2, 'mesero', 'abierta', GETDATE());
SET IDENTITY_INSERT pedidos.orden OFF;

INSERT INTO pedidos.contiene (id_orden, id_platillo, cantidad, precio_unitario) VALUES
(7, 2, 1, 165.00),
(7, 20, 3, 50.00),
(8, 12, 1, 175.00),
(8, 23, 2, 55.00);

GO

-- Revisar
SELECT * FROM personal.gerente;
SELECT * FROM personal.mesero;
SELECT * FROM menu.platillo;
SELECT * FROM reservaciones.mesa;
SELECT * FROM pedidos.cuenta;
SELECT * FROM pedidos.pago;
SELECT * FROM reservaciones.cliente;
