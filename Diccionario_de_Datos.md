# Diccionario de datos — Restaurante Las Camelias

Diseño de la base `RestauranteLasCamelias` (SQL Server) para el sistema con cuatro tipos de usuario: **administrador**, **gerente**, **mesero** y **cliente**.

- 19 tablas agrupadas en 5 esquemas de SQL Server.
- **Sin ciclos:** entre dos tablas hay un solo camino de relaciones, así ningún dato se puede obtener por dos rutas distintas.
- **Sin datos derivados:** montos, totales y estados se calculan en vistas.
- Cada usuario recibe permisos (GRANT) por esquema o por procedimiento.

> Corresponde a los scripts de la carpeta `sql/` (01 a 06).

## Contenido

1. [Esquemas](#1-esquemas)
2. [Diagrama entidad-relación](#2-diagrama-entidad-relación)
3. [Diccionario de datos](#3-diccionario-de-datos)
4. [Relaciones](#4-relaciones)
5. [Usuarios y permisos](#5-usuarios-y-permisos)
6. [Vistas y reportes](#6-vistas-y-reportes)
7. [Decisiones de diseño](#7-decisiones-de-diseño)

---

## 1. Esquemas

| Esquema | Sistema (pizarrón) | Tablas | Quién escribe |
|---|---|---|---|
| `seguridad` | Usuarios creados en SQL Server | `bitacora_admin` | Administrador |
| `personal` | BD Restaurant | `gerente`, `mesero`, `asistencia`, `historial_sueldo` | Gerente |
| `menu` | BD Restaurant | `menu`, `platillo`, `historial_precio` | Gerente |
| `reservaciones` | Sistema de reservaciones | `cliente`, `mesa`, `agenda`, `reservacion` | Cliente (vía procedimientos) |
| `pedidos` | Proyecto pedidos / cuenta | `orden`, `contiene`, `cuenta`, `pago`, `forma_pago`, `factura`, `corte_caja` | Mesero y cliente (vía procedimientos); gerente hace el corte |

Los usuarios son LOGINs de SQL Server; cada persona guarda el nombre de su login en `login_sql`.

---

## 2. Diagrama entidad-relación

Las imágenes están en `docs/`: `MER_Chen_Restaurante_Las_Camelias.png` (conceptual) y `esquema_bd.png` (tablas). GitHub y GitLab también dibujan este bloque:

```mermaid
erDiagram
    gerente {
        int id_gerente PK
        varchar nombre
        varchar apellido
        varchar sucursal
        decimal sueldo
        varchar login_sql "NULL"
    }
    mesero {
        int id_mesero PK
        varchar nombre
        varchar apellido
        varchar zona "1 | 2 | 3 | 4 | Terraza"
        decimal sueldo
        bit activo
        varchar login_sql "NULL"
    }
    asistencia {
        int id_asistencia PK
        int id_mesero FK
        date fecha
        varchar tipo "asistio | falta | permiso | retardo"
        varchar motivo
        varchar estado_permiso "pendiente | aprobado | rechazado"
    }
    historial_sueldo {
        int id_hist_sueldo PK
        int id_mesero FK
        decimal sueldo_anterior
        decimal sueldo_nuevo
        datetime fecha
    }
    menu {
        int id_menu PK
        varchar nombre
        varchar estado "borrador | aprobado | rechazado"
        date vigente_desde
    }
    platillo {
        int id_platillo PK
        int id_menu FK
        varchar categoria
        varchar nombre
        varchar descripcion
        decimal precio
        bit activo
    }
    historial_precio {
        int id_hist_precio PK
        int id_platillo FK
        decimal precio_anterior
        decimal precio_nuevo
        datetime fecha
    }
    cliente {
        int id_cliente PK
        varchar nombre
        varchar apellido
        varchar telefono
        varchar email UK
        varchar rfc
        varchar razon_social
        varchar regimen_fiscal
        char cp_fiscal
        varchar login_sql "NULL"
    }
    mesa {
        int id_mesa PK
        int numero_mesa UK
        varchar zona "1 | 2 | 3 | 4 | Terraza"
        int capacidad
    }
    agenda {
        int id_agenda PK
        date fecha "UQ con hora"
        time hora
    }
    reservacion {
        int id_reservacion PK
        int id_cliente FK
        int id_agenda FK
        int num_personas
        varchar estado "pendiente | confirmada | cancelada | cumplida"
        datetime creada
    }
    orden {
        int id_orden PK
        int id_mesa FK
        int id_mesero FK
        int id_cliente FK "NULL"
        int num_personas
        varchar origen "mesero | cliente"
        varchar estado "abierta | pagada | cancelada"
        datetime fecha
    }
    contiene {
        int id_orden PK, FK
        int id_platillo PK, FK
        int cantidad
        decimal precio_unitario "precio al momento de ordenar"
    }
    cuenta {
        int id_cuenta PK
        int id_orden FK, UK
        int descuento_pct "0 a 10"
        int propina_pct "0 a 25"
        datetime fecha
        int id_corte FK "NULL hasta el corte"
        bit visto_cliente "0 = notificación pendiente"
    }
    pago {
        int id_pago PK
        int id_cuenta FK, UK
        int id_forma_pago FK
        decimal recibido "efectivo"
        char ultimos4 "tarjeta"
    }
    forma_pago {
        int id_forma_pago PK
        varchar descripcion "Efectivo | Tarjeta"
    }
    factura {
        int id_factura PK
        int id_cuenta FK, UK
        varchar uso_cfdi
        datetime fecha
    }
    corte_caja {
        int id_corte PK
        int id_gerente FK
        datetime cerrado_en
    }
    bitacora_admin {
        int id_bitacora PK
        varchar accion
        varchar detalle
        varchar ejecutado_por
        datetime fecha
    }

    mesero     ||--o{ asistencia : "registra"
    mesero     ||--o{ historial_sueldo : "cambia"
    mesero     ||--o{ orden : "atiende"
    mesa       ||--o{ orden : "recibe"
    cliente    |o--o{ orden : "pide"
    cliente    ||--o{ reservacion : "hace"
    agenda     ||--o{ reservacion : "se registra en"
    orden      ||--o{ contiene : "id_orden"
    platillo   ||--o{ contiene : "id_platillo"
    menu       ||--o{ platillo : "incluye"
    platillo   ||--o{ historial_precio : "cambia"
    orden      ||--o| cuenta : "se cobra en"
    cuenta     ||--|| pago : "se paga con"
    forma_pago ||--o{ pago : "tipo"
    cuenta     ||--o| factura : "genera"
    corte_caja |o--o{ cuenta : "cierra"
    gerente    ||--o{ corte_caja : "realiza"
```

---

## 3. Diccionario de datos

Convenciones: **PK** llave primaria · **FK** llave foránea · **UQ** único · `NULL` = opcional. Todas las PK de un solo campo son `INT IDENTITY(1,1)`.

### 3.1 `seguridad`

**`seguridad.bitacora_admin`**: lo que hace el administrador. El administrador entra como `sysadmin` (en la base es `dbo`), por eso no está en ninguna tabla de personas.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_bitacora | INT | PK | |
| accion | VARCHAR(20) | | `CREAR_USUARIO`, `HABILITAR`, `DESHABILITAR`, `CONTRASEÑA`, `RESPALDO`, `RESTAURACION` |
| detalle | VARCHAR(500) | | |
| ejecutado_por | VARCHAR(50) | | Login del administrador (lo llena la app) |
| fecha | DATETIME | | DEFAULT GETDATE() |

### 3.2 `personal`

**`personal.gerente`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_gerente | INT | PK | |
| nombre | VARCHAR(50) | | |
| apellido | VARCHAR(50) | | |
| sucursal | VARCHAR(50) | | |
| sueldo | DECIMAL(10,2) | | CHECK ≥ 0 |
| login_sql | VARCHAR(50) | | Nombre de su LOGIN de SQL Server; NULL si todavía no tiene |

**`personal.mesero`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_mesero | INT | PK | |
| nombre | VARCHAR(50) | | |
| apellido | VARCHAR(50) | | |
| zona | VARCHAR(10) | | CHECK `1`, `2`, `3`, `4`, `Terraza`; atiende las mesas de esa zona |
| sueldo | DECIMAL(10,2) | | CHECK ≥ 0; cada cambio va a `historial_sueldo` |
| activo | BIT | | DEFAULT 1; si es 0 no puede iniciar sesión |
| login_sql | VARCHAR(50) | | Nombre de su LOGIN; NULL si todavía no tiene |

**`personal.asistencia`**: un registro por mesero por día.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_asistencia | INT | PK | |
| id_mesero | INT | FK → `personal.mesero` | UQ (`id_mesero`, `fecha`) |
| fecha | DATE | | |
| tipo | VARCHAR(10) | | `asistio`, `falta`, `retardo`, `permiso` |
| motivo | VARCHAR(200) | | NULL |
| estado_permiso | VARCHAR(10) | | `pendiente`, `aprobado`, `rechazado`; solo si `tipo = 'permiso'` |

**`personal.historial_sueldo`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_hist_sueldo | INT | PK | |
| id_mesero | INT | FK → `personal.mesero` | |
| sueldo_anterior | DECIMAL(10,2) | | |
| sueldo_nuevo | DECIMAL(10,2) | | |
| fecha | DATETIME | | DEFAULT GETDATE() |

### 3.3 `menu`

**`menu.menu`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_menu | INT | PK | |
| nombre | VARCHAR(60) | | |
| estado | VARCHAR(10) | | `borrador`, `aprobado`, `rechazado` |
| vigente_desde | DATE | | NULL hasta aprobarse |

**`menu.platillo`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_platillo | INT | PK | |
| id_menu | INT | FK → `menu.menu` | |
| categoria | VARCHAR(50) | | |
| nombre | VARCHAR(100) | | |
| descripcion | VARCHAR(MAX) | | NULL |
| precio | DECIMAL(10,2) | | CHECK > 0; cada cambio va a `historial_precio` |
| activo | BIT | | DEFAULT 1 |

**`menu.historial_precio`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_hist_precio | INT | PK | |
| id_platillo | INT | FK → `menu.platillo` | |
| precio_anterior | DECIMAL(10,2) | | |
| precio_nuevo | DECIMAL(10,2) | | |
| fecha | DATETIME | | DEFAULT GETDATE() |

### 3.4 `reservaciones`

**`reservaciones.cliente`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_cliente | INT | PK | |
| nombre | VARCHAR(50) | | |
| apellido | VARCHAR(50) | | |
| telefono | VARCHAR(15) | | NULL |
| email | VARCHAR(100) | UQ | |
| rfc | VARCHAR(13) | | NULL; solo para factura |
| razon_social | VARCHAR(150) | | NULL |
| regimen_fiscal | VARCHAR(3) | | NULL |
| cp_fiscal | CHAR(5) | | NULL |
| login_sql | VARCHAR(50) | | Nombre de su LOGIN; NULL si no usa la app |

**`reservaciones.mesa`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_mesa | INT | PK | |
| numero_mesa | INT | UQ | |
| zona | VARCHAR(10) | | CHECK `1`, `2`, `3`, `4`, `Terraza` |
| capacidad | INT | | CHECK > 0 |

Si la mesa está libre u ocupada **no se guarda**: lo calcula `vw_estado_mesas`.

**`reservaciones.agenda`**: cada fecha y hora en que hay reservaciones. Aquí quedan registradas todas: una fila de agenda puede tener muchas reservaciones. La crea `sp_crear_reservacion` la primera vez que alguien reserva en esa fecha y hora.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_agenda | INT | PK | |
| fecha | DATE | UQ (`fecha`, `hora`) | |
| hora | TIME(0) | UQ (`fecha`, `hora`) | |

**`reservaciones.reservacion`**: aparta personas en una fecha y hora de la agenda. La mesa se elige cuando el cliente llega (al abrir la orden). `vw_reservaciones` la junta con la agenda y arma `fecha_hora`.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_reservacion | INT | PK | |
| id_cliente | INT | FK → `reservaciones.cliente` | |
| id_agenda | INT | FK → `reservaciones.agenda` | Fecha y hora de la reservación |
| num_personas | INT | | Personas esperadas |
| estado | VARCHAR(10) | | `pendiente`, `confirmada`, `cancelada`, `cumplida` |
| creada | DATETIME | | DEFAULT GETDATE() |

### 3.5 `pedidos`

**`pedidos.orden`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_orden | INT | PK | |
| id_mesa | INT | FK → `reservaciones.mesa` | |
| id_mesero | INT | FK → `personal.mesero` | Quién atendió; debe ser de la zona de la mesa (lo valida `sp_abrir_mesa`) |
| id_cliente | INT | FK → `reservaciones.cliente` | NULL si el cliente no se identificó |
| num_personas | INT | | Personas que llegaron |
| origen | VARCHAR(10) | | `mesero`, `cliente` |
| estado | VARCHAR(10) | | `abierta`, `pagada`, `cancelada` |
| fecha | DATETIME | | DEFAULT GETDATE() |

**`pedidos.contiene`**: la relación **N:N** *Contiene* (una orden tiene muchos platillos y un platillo está en muchas órdenes). Por ser N:N se convierte en tabla: sus dos llaves foráneas forman juntas la llave primaria, y guarda los atributos de la relación (`cantidad`, `precio_unitario`).

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_orden | INT | PK, FK → `pedidos.orden` | |
| id_platillo | INT | PK, FK → `menu.platillo` | |
| cantidad | INT | | CHECK > 0 |
| precio_unitario | DECIMAL(10,2) | | Copia de `platillo.precio` al agregarlo |

**`pedidos.cuenta`**: solo guarda lo que no se puede calcular. Subtotal, descuento, propina, total y folio los calcula `pedidos.vw_cuentas`.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_cuenta | INT | PK | Folio del recibo = `R-` + id_cuenta |
| id_orden | INT | FK → `pedidos.orden`, UQ | 1:1 con la orden |
| descuento_pct | INT | | CHECK 0–10 |
| propina_pct | INT | | CHECK 0–25 |
| fecha | DATETIME | | DEFAULT GETDATE() |
| id_corte | INT | FK → `pedidos.corte_caja` | NULL hasta que se hace el corte |
| visto_cliente | BIT | | DEFAULT 0. Cuando el mesero cobra queda en 0; `sp_recibos_nuevos` le muestra el recibo al cliente (notificación) y lo pone en 1 |

**`pedidos.pago`**: un pago por cuenta. El monto y la fecha son los de la cuenta.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_pago | INT | PK | |
| id_cuenta | INT | FK → `pedidos.cuenta`, UQ | |
| id_forma_pago | INT | FK → `pedidos.forma_pago` | |
| recibido | DECIMAL(10,2) | | Solo efectivo; el cambio = recibido − total |
| ultimos4 | CHAR(4) | | Solo tarjeta; nunca se guarda el número completo |

**`pedidos.forma_pago`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_forma_pago | INT | PK | |
| descripcion | VARCHAR(50) | | `Efectivo`, `Tarjeta` |

**`pedidos.factura`**: solo las cuentas que pidieron factura. RFC y razón social se leen del cliente de la orden; el folio es `F-` + id_cuenta.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_factura | INT | PK | |
| id_cuenta | INT | FK → `pedidos.cuenta`, UQ | Una factura por cuenta |
| uso_cfdi | VARCHAR(4) | | `G03`, `G01`, `S01` |
| fecha | DATETIME | | DEFAULT GETDATE() |

**`pedidos.corte_caja`**: solo quién y cuándo. Los totales los suma `pedidos.vw_cortes` de las cuentas del corte.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_corte | INT | PK | |
| id_gerente | INT | FK → `personal.gerente` | Quién hizo el corte |
| cerrado_en | DATETIME | | DEFAULT GETDATE(); un corte por día (lo valida `sp_corte_caja`) |

---

## 4. Relaciones

17 relaciones entre 18 tablas conectadas (la N:N *Contiene* cuenta dos veces porque es la tabla `contiene` con dos FK) (más `bitacora_admin`, que no se relaciona): es un **árbol**, no hay ciclos.

| Tabla hija (N) | FK | Tabla padre (1) | Relación | Cardinalidad |
|---|---|---|---|---|
| asistencia | id_mesero | mesero | Registra | N : 1 |
| historial_sueldo | id_mesero | mesero | Cambia | N : 1 |
| orden | id_mesero | mesero | Atiende | N : 1 |
| orden | id_mesa | mesa | Recibe | N : 1 |
| orden | id_cliente | cliente | Pide | N : 0..1 |
| reservacion | id_cliente | cliente | Hace | N : 1 |
| reservacion | id_agenda | agenda | Se registra en | N : 1 |
| contiene | id_orden | orden | Contiene (N:N) | N : 1 |
| contiene | id_platillo | platillo | Contiene (N:N) | N : 1 |
| platillo | id_menu | menu | Incluye | N : 1 |
| historial_precio | id_platillo | platillo | Cambia | N : 1 |
| cuenta | id_orden | orden | Se cobra | 1 : 1 |
| pago | id_cuenta | cuenta | Se paga | 1 : 1 |
| pago | id_forma_pago | forma_pago | Tipo | N : 1 |
| factura | id_cuenta | cuenta | Genera | 0..1 : 1 |
| cuenta | id_corte | corte_caja | Cierra | N : 0..1 |
| corte_caja | id_gerente | gerente | Realiza | N : 1 |

---

## 5. Usuarios y permisos

Igual que el ejemplo de clase: **CREATE LOGIN** (servidor) → **CREATE USER** (base) → **GRANT** (permisos). Script: `sql/05_usuarios.sql`.

### Inicio de sesión

1. La app se conecta a SQL Server con el usuario y la contraseña escritos.
2. Si SQL Server rechaza la conexión, la app muestra el mensaje de error.
3. Si conecta, llama `seguridad.sp_mi_usuario`, que con `USER_NAME()` busca ese nombre en `login_sql` de `gerente`, `mesero` o `cliente`. **La tabla donde está define el rol** (no se guarda aparte). El administrador entra como `dbo`.
4. Los procedimientos usan lo mismo: un mesero solo toca mesas de su zona y un cliente solo sus órdenes y reservaciones.

### Matriz

| Rol | Nivel en SQL Server | Puede | No puede |
|---|---|---|---|
| **Administrador** | Login en el rol de servidor `sysadmin` (entra a la base como `dbo`) | Crear logins y usuarios, habilitarlos o deshabilitarlos, cambiar contraseñas, BACKUP y RESTORE. Todo se registra en `seguridad.bitacora_admin`. | Su panel no muestra la operación del restaurante. |
| **Gerente** | Login con base por defecto `RestauranteLasCamelias` (no tiene usuario en otras bases) | `SELECT, INSERT, UPDATE` y `EXECUTE` en `personal` y `menu` (meseros, sueldos, zonas, asistencias y permisos, aprobar menús, precios). `SELECT` en `pedidos` y `reservaciones` (reportes). `EXECUTE` de `sp_corte_caja`. | Crear logins, restaurar, entrar a otras bases, modificar cuentas cobradas. |
| **Mesero** | Usuario de la base | `EXECUTE` de los procedimientos de mesas, órdenes, cobro (es el único que cobra), historial de sus cobros, factura y permisos; `SELECT` de `menu.vw_menu_aprobado`. Solo mesas de su zona. | Leer tablas directamente, ver sueldos, asistencias o reportes, cambiar precios. |
| **Cliente** | Usuario de la base | `EXECUTE` de los procedimientos de reservaciones, abrir mesa (sentarse) y ver su mesa, notificación de recibos, historial de pagos, factura y datos; `SELECT` de `menu.vw_menu_aprobado`. | Ordenar o pagar (lo hace el mesero); ver datos de personal o de otros clientes. |

Los permisos se dan directo a cada usuario con GRANT. La misma lista está en `app/permisos.py` para cuando el administrador crea un usuario desde la app. Si un usuario está habilitado lo decide SQL Server (`ALTER LOGIN … ENABLE / DISABLE`).

### Restauración

`RESTORE DATABASE` se ejecuta desde `master` y con la base sin otras conexiones (`ALTER DATABASE RestauranteLasCamelias SET SINGLE_USER WITH ROLLBACK IMMEDIATE`). Por eso el panel del administrador abre una conexión a `master` para respaldar y restaurar. Script: `sql/06_respaldo_y_restauracion.sql`.

---

## 6. Vistas y reportes

| Vista | Responde | Sale de |
|---|---|---|
| `reservaciones.vw_estado_mesas` | Si cada mesa está libre u ocupada | mesa, orden |
| `reservaciones.vw_reservaciones` | Cada reservación con su fecha y hora de la agenda | reservacion, agenda |
| `reservaciones.vw_agenda` | Cuántas reservaciones y personas hay en cada fecha y hora | agenda, reservacion |
| `menu.vw_menu_aprobado` | Platillos que se pueden pedir (activos y de menús aprobados) | platillo, menu |
| `pedidos.vw_cuenta_subtotal` / `pedidos.vw_cuentas` | Subtotal, descuento, propina, total y folio de cada cuenta | cuenta, contiene |
| `pedidos.vw_detalle_orden` | Detalle de la orden: cada platillo pedido con su cantidad, precio, importe y el total de la orden | contiene, orden, platillo, mesa, mesero, cliente |
| `pedidos.vw_recibos` | Cada recibo con mesa, mesero, cliente, forma de pago, recibido y cambio | vw_cuentas, orden, mesa, mesero, cliente, pago, forma_pago |
| `pedidos.vw_corte_dia` | Efectivo, tarjeta, propinas y órdenes cobradas que aún no tienen corte | vw_cuentas, pago |
| `pedidos.vw_cortes` | Cortes de caja anteriores, con totales sumados de sus cuentas | corte_caja, vw_cuentas, pago, gerente |
| `personal.vw_ventas_mesero` | Quién vendió más y quién menos (todo el historial) | mesero, orden, vw_cuentas |
| `personal.vw_ventas_mesero_hoy` | Lo mismo, solo lo cobrado hoy | mesero, orden, vw_cuentas |
| `personal.vw_asistencia` | Detalle de asistencias, faltas, retardos y permisos | asistencia, mesero |
| `personal.vw_resumen_asistencia` | Conteo por mesero: asistencias, retardos, faltas y permisos | asistencia, mesero |
| `menu.vw_platillos_vendidos` | Platillos más y menos vendidos | contiene, orden, platillo |
| `menu.vw_cambios_precio` | Historial de precios | historial_precio, platillo |
| `personal.vw_cambios_sueldo` | Historial de sueldos | historial_sueldo, mesero |

**Corte de caja:** `pedidos.sp_corte_caja` crea el registro en `corte_caja` y marca con su `id_corte` todas las cuentas cobradas que aún no tienen corte. Los totales salen de esas cuentas, así que el corte no cambia después.

---

## 7. Decisiones de diseño

**Modelo sin ciclos.** En la versión anterior había caminos que se cerraban (por ejemplo Mesero → Zona → Mesa → Orden → Mesero, o Cliente → Reservación → Mesa → Orden → Cliente): el mismo dato se podía obtener por dos rutas. Se corrigió así:

| Ciclo | Cómo se rompió |
|---|---|
| Mesero → Zona → Mesa → Orden → Mesero | Ya no hay tabla `zona`: la zona es un atributo de `mesa` y de `mesero` (con CHECK de valores válidos). |
| Cliente → Reservación → Mesa → Orden → Cliente | La reservación ya no tiene mesa: aparta personas en una fecha y hora de la agenda, y la mesa se elige al llegar. |
| Usuario → Gerente / Mesero / Cliente → … → Usuario | Ya no hay tabla `usuario`: cada persona guarda su `login_sql` y el rol sale de la tabla donde está. |
| Gerente → Asistencia / Historiales / Menú → … → Gerente | Con un solo gerente, quien aprueba o cambia siempre es él; solo se guarda quién hizo cada corte de caja. |

**Sin datos derivados:**

| No se guarda | Se obtiene de |
|---|---|
| `mesa.estado` | Órdenes abiertas (`vw_estado_mesas`) |
| Subtotal, descuento, propina y total de la cuenta | Detalle de la orden y porcentajes (`vw_cuentas`) |
| Totales y fecha del corte | Cuentas del corte y `cerrado_en` (`vw_cortes`) |
| Monto y fecha del pago | Total y fecha de la cuenta |
| Recibo, folios, RFC y razón social en la factura | La cuenta (folio `R-`/`F-` + número) y el cliente de la orden |
| Rol del usuario y si está activo | La tabla donde está su `login_sql` y el estado del LOGIN en SQL Server |

**Lo que parece repetido pero se queda:**

| Se queda | Por qué |
|---|---|
| `contiene.precio_unitario` | Es el precio del momento de la venta, no el actual. |
| `num_personas` en `reservacion` y en `orden` | Personas esperadas contra personas que llegaron. |
| `historial_*.…_anterior` | El historial necesita el valor que había antes del primer cambio. |
| `zona` en `mesa` y en `mesero` | Es la regla de qué mesas atiende cada mesero; como atributo no forma ciclo. |

Otras decisiones: una sola sucursal, gerente y mesero en tablas separadas (como en el diagrama de la libreta) y un login de SQL Server por usuario, también para los clientes de prueba (`ana`, `carlos`, `sofia`).
