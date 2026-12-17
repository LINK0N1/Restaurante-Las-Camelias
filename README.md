# Restaurante Las Camelias

Sistema de reservaciones, pedidos y cuentas para restaurante, con base de datos en **SQL Server** e interfaz de escritorio en **Python** (CustomTkinter).

Cada persona entra con **su propio usuario de SQL Server** y ve solo lo que le corresponde:

| Rol | Qué hace |
|---|---|
| **Administrador** | Crea usuarios (LOGIN + USER + permisos), los habilita o deshabilita, cambia contraseñas, respalda y restaura la base. |
| **Gerente** | Administra meseros, sueldos, asistencias y permisos; aprueba o desaprueba menús y cambia precios; ve reportes (quién vendió más y menos, platillos, faltas), los recibos de todos los meseros y hace el corte de caja. |
| **Mesero** | Ve las mesas de su zona, abre mesas (a clientes con reservación, a clientes registrados o a público general), toma la orden y **es el único que cobra** (efectivo con cambio o tarjeta). Ve el historial de los recibos que ha cobrado y puede pedir permiso para faltar. |
| **Cliente** | Se sienta en una mesa libre (abre mesa) y ve lo que le han servido, ve el menú, reserva y cancela reservaciones, **recibe una notificación con su recibo** cuando el mesero le cobra, ve su historial de pagos, pide factura y actualiza sus datos. No ordena ni paga desde la app. |

```
 Mesero 1 ─┐
 Mesero 2 ─┼──▶  Servidor de BD (SQL Server)  ◀── Gerente
 Cliente  ─┘              ▲
                     Administrador
```

---

## Archivos

| Archivo | Contenido |
|---|---|
| `sql/01_base_y_tablas.sql` | Crea la base `RestauranteLasCamelias`, los 5 esquemas y las 19 tablas. **Borra la base si ya existía.** |
| `sql/02_datos.sql` | Datos de prueba: zonas, meseros, mesas, menú, clientes, ventas de días anteriores y dos mesas ocupadas. |
| `sql/03_vistas.sql` | Vistas: estado de las mesas, menú aprobado y todos los reportes del gerente. |
| `sql/04_procedimientos.sql` | Procedimientos almacenados que usa la interfaz (con transacciones COMMIT / ROLLBACK). |
| `sql/05_usuarios.sql` | LOGIN, USER y GRANT de cada usuario de prueba. |
| `sql/06_respaldo_y_restauracion.sql` | BACKUP y RESTORE a mano (lo mismo que hace el panel del administrador). |
| `app/main.py` | Inicio de sesión; abre el panel según el rol. |
| `app/panel_admin.py`, `panel_gerente.py`, `panel_mesero.py`, `panel_cliente.py` | Un panel por rol. |
| `app/orden.py` | Pantalla de la orden (menú + “Tu orden” + cobro) del mesero; al cliente solo le muestra el menú. También arma los recibos del historial. |
| `app/ui.py` | Diseño compartido: colores, botones, tablas, recibo y diálogo de pago. |
| `app/db.py` | Conexión a SQL Server. |
| `app/permisos.py` | Los mismos GRANT de `05_usuarios.sql`; el administrador los usa al crear usuarios. |
| `config.ejemplo.ini` | Servidor y base. Cópienlo como `config.ini` para cambiar la IP. |
| `docs/esquema_bd.png` | Modelo lógico (tablas, columnas y llaves). |
| `docs/MER_Chen_Restaurante_Las_Camelias.png` | Modelo entidad-relación conceptual (notación Chen). |
| `docs/Casos_de_Uso_Restaurante_Las_Camelias.png` | Diagrama de casos de uso. |

---

## Instalación

### 1. Preparar SQL Server (una sola vez)

Sin esto ningún usuario con contraseña puede entrar (es el error *“No hay ningún proceso en el otro extremo de la canalización”*).

1. **Servicio encendido:** `Windows + R` → `services.msc` → **SQL Server (MSSQLSERVER)** o **(SQLEXPRESS)** debe estar *En ejecución*.
2. **Modo mixto:** en SSMS, clic derecho sobre el servidor → **Properties** → **Security** → **SQL Server and Windows Authentication mode** → OK.
3. **Reiniciar el servicio** (clic derecho en el servidor → Restart). Sin reiniciar, el modo mixto no aplica.
4. Para conectarse desde otras computadoras: en **SQL Server Configuration Manager** → *SQL Server Network Configuration* → *Protocols* → habilitar **TCP/IP**, reiniciar el servicio y abrir el puerto **1433** en el Firewall de Windows.

Para revisar el modo: `SELECT SERVERPROPERTY('IsIntegratedSecurityOnly');` → **0** = mixto (bien), **1** = solo Windows.

### 2. Crear la base

En SSMS, conectado con **Windows Authentication**, ejecuten en orden:

```
sql/01_base_y_tablas.sql
sql/02_datos.sql
sql/03_vistas.sql
sql/04_procedimientos.sql
sql/05_usuarios.sql
```

### 3. Correr la interfaz

```bash
pip install -r requirements.txt
python app/main.py
```

Requiere Python 3.10+ y el **ODBC Driver 17 o 18 for SQL Server**. Si SQL Server no está en la misma computadora (o es SQL Express), copien `config.ejemplo.ini` como `config.ini` y cambien `servidor` (por ejemplo `192.168.1.50` o `localhost\SQLEXPRESS`). `config.ini` no se sube al repo.

### Usuarios de prueba

Contraseña de todos: **`Camelias2026*`**

| Usuario | Rol | Persona |
|---|---|---|
| `admin` | Administrador | — |
| `gerente` | Gerente | Rosa Hernández |
| `lionel` | Mesero | Zona 1 (tiene la mesa 1 ocupada) |
| `gigi` | Mesero | Zona 2 |
| `leo` | Mesero | Zona 3 (tiene la mesa 11 ocupada) |
| `lupita` | Mesero | Zona 4 |
| `amaury` | Mesero | Terraza |
| `ana` | Cliente | Tiene RFC: puede pedir factura |
| `carlos` | Cliente | Tiene una reservación el 19/12 |
| `sofia` | Cliente | Tiene una reservación el 24/12 |

### Si no pueden iniciar sesión

| Mensaje en la app | Qué revisar |
|---|---|
| El servidor rechazó la conexión… modo mixto | Pasos 2 y 3 de *Preparar SQL Server*. |
| Usuario o contraseña incorrectos | Que se haya corrido `05_usuarios.sql`. |
| No se pudo conectar a … | Que el servicio esté encendido y la IP de `config.ini` (y TCP/IP + firewall si es en red). |
| Tu usuario está deshabilitado | El administrador lo habilita en *Usuarios*. |
| Falta instalar el ODBC Driver | Instalar *ODBC Driver 18 for SQL Server*. |

También se puede probar el usuario en SSMS: *Connect → Database Engine → SQL Server Authentication*.

---

# Esquema de base de datos

19 tablas en 5 esquemas de SQL Server. Cada esquema agrupa las tablas de un sistema del pizarrón, y los permisos se dan por esquema o por procedimiento.

**Sin ciclos:** las relaciones forman un árbol; entre dos tablas hay un solo camino, así ningún dato se puede obtener por dos rutas. **Sin datos derivados:** montos, totales y estados se calculan en vistas.

**Colores por esquema:** gris `seguridad` · azul `personal` · ocre `menu` · verde `reservaciones` · vino `pedidos`
N = muchos · 1 = uno · PK llave primaria · FK llave foránea · PF ambas

![Modelo lógico de Restaurante Las Camelias: 19 tablas en 5 esquemas](docs/esquema_bd.png)

![Modelo entidad-relación (Chen)](docs/MER_Chen_Restaurante_Las_Camelias.png)

![Casos de uso](docs/Casos_de_Uso_Restaurante_Las_Camelias.png)

La orden es el centro: une mesa, mesero y, si se identificó, al cliente; de ella salen el detalle (con el precio congelado), la cuenta, su pago y, si se pide, la factura; cada cuenta queda dentro de un corte de caja.

## Esquemas

| Esquema | Pizarrón | Tablas | Quién escribe |
|---|---|---|---|
| `seguridad` | Usuarios creados en SQL Server | bitacora_admin | Administrador |
| `personal` | BD Restaurant | gerente, mesero, asistencia, historial_sueldo | Gerente |
| `menu` | BD Restaurant | menu, platillo, historial_precio | Gerente |
| `reservaciones` | Sistema de reservaciones | cliente, mesa, agenda, reservacion | Cliente (vía procedimientos) |
| `pedidos` | Proyecto pedidos / cuenta | orden, contiene, cuenta, pago, forma_pago, factura, corte_caja | Mesero y cliente (vía procedimientos); gerente hace el corte |

## Usuarios y permisos

Igual que el ejemplo de clase: **CREATE LOGIN** (servidor) → **CREATE USER** (base) → **GRANT** (permisos).

1. La app se conecta con el usuario y la contraseña que se escriben; **SQL Server** los valida.
2. Ya conectada, llama `seguridad.sp_mi_usuario`, que con `USER_NAME()` busca ese nombre en `login_sql` de `gerente`, `mesero` o `cliente`; la tabla donde está define su rol. La app abre ese panel.
3. Los procedimientos también usan `USER_NAME()`: un mesero solo toca mesas de su zona y un cliente solo sus órdenes y reservaciones, aunque alguien llame el procedimiento a mano.

| Rol | Nivel en SQL Server | Permisos |
|---|---|---|
| **Administrador** | Login en el rol de servidor `sysadmin` (entra a la base como `dbo`) | Todo: crear logins y usuarios, BACKUP y RESTORE. Cada acción queda en `seguridad.bitacora_admin`. |
| **Gerente** | Login con base por defecto `RestauranteLasCamelias` (no tiene usuario en otras bases) | `SELECT, INSERT, UPDATE` en `personal` y `menu`; `EXECUTE` de sus procedimientos; `SELECT` en `pedidos` y `reservaciones` (reportes); `EXECUTE` de `sp_corte_caja`. No modifica cuentas cobradas. |
| **Mesero** | Usuario de la base | Solo `EXECUTE` de los procedimientos de mesas, órdenes, cobro, historial de cobros y permisos, y `SELECT` del menú aprobado. No lee tablas directamente. |
| **Cliente** | Usuario de la base | Solo `EXECUTE` de los procedimientos de reservaciones, abrir mesa y ver su mesa, recibos (notificación, historial y factura) y datos, y `SELECT` del menú aprobado. No puede ordenar ni cobrar. |

> RESTORE se ejecuta desde `master` y con la base en `SINGLE_USER`, por eso el panel del administrador abre una segunda conexión a `master` para respaldar y restaurar.

## Vistas (reportes)

Se calculan con lo que ya está guardado, así nunca se desfasan. Ni los montos de las cuentas ni los totales del corte se guardan: el corte solo registra quién y cuándo, y cada cuenta cobrada queda ligada a él.

| Vista | Responde |
|---|---|
| `reservaciones.vw_estado_mesas` | Si cada mesa está libre u ocupada |
| `reservaciones.vw_reservaciones` | Cada reservación con su fecha y hora tomadas de la agenda |
| `reservaciones.vw_agenda` | Cuántas reservaciones y personas hay en cada fecha y hora |
| `menu.vw_menu_aprobado` | Platillos que se pueden pedir (activos y de menús aprobados) |
| `pedidos.vw_cuentas` | Subtotal, descuento, propina, total y folio de cada cuenta (desde el detalle y los porcentajes) |
| `pedidos.vw_detalle_orden` | Detalle de la orden: todo lo que pidió cada orden (mesa, mesero, cliente, platillo, cantidad, precio, importe y total) |
| `pedidos.vw_recibos` | Cada recibo con mesa, mesero, cliente, forma de pago y cambio (historial del cliente, del mesero y del gerente) |
| `pedidos.vw_corte_dia` | Efectivo, tarjeta, propinas y órdenes cobradas sin corte |
| `pedidos.vw_cortes` | Cortes de caja anteriores, con sus totales sumados de sus cuentas |
| `personal.vw_ventas_mesero` / `vw_ventas_mesero_hoy` | Quién vendió más y quién menos (histórico y de hoy) |
| `personal.vw_asistencia` / `vw_resumen_asistencia` | Quién faltó, llegó tarde o pidió permiso, y si se aprobó |
| `menu.vw_platillos_vendidos` | Platillos más y menos vendidos |
| `menu.vw_cambios_precio` / `personal.vw_cambios_sueldo` | Historial de precios y sueldos, y quién los cambió |

## Procedimientos con transacción

| Procedimiento | Qué protege el ROLLBACK |
|---|---|
| `reservaciones.sp_crear_reservacion` | La fecha y hora se registran en la agenda y la reservación se liga a ella; si algo falla, no queda ninguna de las dos. |
| `pedidos.sp_abrir_mesa` | Si dos meseros abren la misma mesa al mismo tiempo, se deshace la segunda orden. |
| `pedidos.sp_recibos_nuevos` | El cliente ve sus recibos nuevos y se marcan como vistos en la misma transacción. |
| `pedidos.sp_cobrar` | Solo el mesero cobra. Cuenta + pago + orden pagada van juntos; si el total que calcula la vista no coincide con lo cobrado, no se guarda nada. |
| `pedidos.sp_corte_caja` | Si alguien cobra mientras se hace el corte, se deshace y se pide repetirlo. |
| `personal.sp_guardar_mesero`, `menu.sp_guardar_platillo` | El cambio y su registro en el historial se guardan juntos. |

## Decisiones de diseño

- **Relación N:N → tabla.** Orden y platillo son N:N, así que la relación *Contiene* es la tabla `pedidos.contiene`, con las FK `id_orden` e `id_platillo` (juntas son la PK) y los atributos `cantidad` y `precio_unitario`.
- **El precio se congela en `contiene.precio_unitario`.** Si el gerente cambia un precio, las cuentas viejas no cambian.
- **Sin ciclos.** Se quitaron las tablas `zona` y `usuario`: la zona es un atributo de `mesa` y `mesero`, y cada persona guarda su `login_sql` (el rol sale de la tabla donde está). La reservación aparta fecha, hora y personas, y la mesa se elige al llegar. El gerente solo se relaciona con el corte de caja (con un solo gerente, quien aprueba o cambia siempre es él).
- **Agenda.** Todas las reservaciones quedan registradas en `reservaciones.agenda` (una fila por fecha y hora, sin repetirse). La reservación solo guarda `id_agenda`, así la fecha y la hora no se repiten en cada reservación. Es 1:N, por eso no se vuelve tabla intermedia.
- **El estado de la mesa se calcula, no se guarda** (`vw_estado_mesas`).
- **Sin datos derivados.** `cuenta` solo guarda los porcentajes; subtotal, montos y total los calcula `vw_cuentas`. `corte_caja` solo guarda quién y cuándo; sus totales los suma `vw_cortes`.
- **`pago`** (uno por cuenta) guarda la forma de pago, el efectivo recibido y los últimos 4 dígitos; el monto y la fecha son los de la cuenta.
- **`factura`**: toda cuenta ya es su recibo (folio `R-` + número); solo se guardan las facturas con su uso de CFDI, y el RFC se lee del cliente.
- **Se quedan a propósito:** `contiene.precio_unitario` (precio del momento), `num_personas` en reservación y orden (esperadas contra las que llegaron) y `historial_*.…_anterior`.
- **Una sola sucursal, gerente y mesero en tablas separadas, y un login de SQL Server por usuario** (también para los clientes de prueba).
