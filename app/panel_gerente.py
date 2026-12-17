
"""Panel del gerente: meseros y sueldos, asistencias y permisos, aprobar menús y cambiar precios,
reportes (ventas por mesero, platillos, asistencia), recibos de todos los meseros y corte de caja."""
import traceback
from datetime import date
from tkinter import messagebox

import customtkinter as ctk
import pyodbc

from db import err_msg
from orden import datos_recibo
from ui import (CARD, F, INK, MUTED, Chips, FormDialog, ReceiptWindow, TopBar, boton, entrada,
                etiqueta_estado, fmt_fecha, limpiar, money, parse_fecha, stat, tabla, titulo)

SECCIONES = ["Meseros", "Asistencia", "Menús", "Reportes", "Recibos", "Caja"]
TIPOS = {"Sin registro": None, "Asistió": "asistio", "Retardo": "retardo", "Falta": "falta", "Permiso": "permiso"}
TIPO_TXT = {v: k for k, v in TIPOS.items()}
ZONAS = ["1", "2", "3", "4", "Terraza"]          # las mismas del CHECK de mesa y mesero


class PanelGerente(ctk.CTkFrame):
    def __init__(self, app):
        super().__init__(app, fg_color="transparent")
        self.app, self.db, self.yo = app, app.db, app.yo
        self.menu_sel = None
        TopBar(self, app, f"Gerente · {self.yo.zona}").pack(fill="x")
        nav = ctk.CTkFrame(self, fg_color="transparent")
        nav.pack(fill="x", padx=20, pady=(14, 0))
        self.chips = Chips(nav, SECCIONES, self.ir)
        self.chips.pack(side="left")
        self.work = ctk.CTkFrame(self, fg_color="transparent")
        self.work.pack(fill="both", expand=True, padx=20, pady=14)
        self.ir("Meseros")

    def ir(self, seccion):
        self.seccion = seccion
        self.chips.select(seccion, notify=False)
        limpiar(self.work)
        s = ctk.CTkScrollableFrame(self.work, fg_color="transparent")
        s.pack(fill="both", expand=True)
        try:
            self.mostrar(seccion, s)
        except pyodbc.Error as e:
            # Si falla una consulta (por ejemplo, falta una vista), se ve el error en vez de una pantalla vacía
            ctk.CTkLabel(s, text=f"No se pudo cargar {seccion}:\n{err_msg(e)}", text_color="#e11900",
                         justify="left", wraplength=900).pack(anchor="w", pady=12)
        except Exception:
            # Cualquier otro error de Python también se muestra (y queda en la terminal)
            detalle = traceback.format_exc()
            print(detalle)
            ctk.CTkLabel(s, text=f"Error al mostrar {seccion}:\n{detalle[-700:]}", text_color="#e11900",
                         justify="left", wraplength=900, font=("Consolas", 12)).pack(anchor="w", pady=12)

    def mostrar(self, seccion, s):
        {"Meseros": self.meseros, "Asistencia": self.asistencia, "Menús": self.menus,
         "Reportes": self.reportes, "Recibos": self.recibos, "Caja": self.caja}[seccion](s)

    def recargar(self):
        self.ir(self.seccion)

    def ejecutar(self, sp, *params):
        """Llama un procedimiento; regresa (filas, None) o (None, texto_error)."""
        try:
            return self.db.call(sp, *params), None
        except pyodbc.Error as e:
            return None, err_msg(e)

    # ------------------------- MESEROS -------------------------
    def meseros(self, s):
        head = ctk.CTkFrame(s, fg_color="transparent")
        head.pack(fill="x")
        titulo(head, "Meseros").pack(side="left")
        boton(head, "+ Nuevo mesero", lambda: self.editar_mesero(None)).pack(side="right")
        ctk.CTkLabel(s, text="Datos, zona y sueldo de cada mesero. Los cambios de sueldo quedan en el historial.",
                     text_color=MUTED).pack(anchor="w", pady=(0, 10))
        meseros = self.db.query(
            "SELECT id_mesero, nombre, apellido, zona, sueldo, activo FROM personal.mesero "
            "ORDER BY activo DESC, nombre")
        filas = [[f"{m.nombre} {m.apellido}", m.zona, money(m.sueldo), "Activo" if m.activo else "Inactivo"]
                 for m in meseros]
        tabla(s, [("Nombre", 200, "w"), ("Zona", 90, "w"), ("Sueldo", 110, "e"), ("Estado", 90, "w")], filas,
              lambda i: [("Editar", lambda m=meseros[i]: self.editar_mesero(m), False)]).pack(fill="x")

        titulo(s, "Cambios de sueldo", 18).pack(anchor="w", pady=(24, 6))
        hist = self.db.query("SELECT fecha, mesero, sueldo_anterior, sueldo_nuevo "
                             "FROM personal.vw_cambios_sueldo ORDER BY fecha DESC")
        tabla(s, [("Fecha", 130, "w"), ("Mesero", 200, "w"), ("Antes", 110, "e"), ("Ahora", 110, "e")],
              [[fmt_fecha(h.fecha), h.mesero, money(h.sueldo_anterior), money(h.sueldo_nuevo)]
               for h in hist]).pack(fill="x")

    def editar_mesero(self, m):
        nombres = [f"Zona {z}" for z in ZONAS]
        actual = f"Zona {m.zona}" if m else nombres[0]

        def ok(d):
            if not d["nombre"] or not d["apellido"]:
                return "Escribe nombre y apellido."
            try:
                sueldo = float(d["sueldo"].replace(",", "").replace("$", ""))
            except ValueError:
                return "El sueldo no es válido."
            zona = ZONAS[nombres.index(d["zona"])]
            _, error = self.ejecutar("personal.sp_guardar_mesero", m.id_mesero if m else None, d["nombre"],
                                     d["apellido"], zona, sueldo, d["activo"])
            if not error:
                self.recargar()
            return error
        FormDialog(self, "Editar mesero" if m else "Nuevo mesero", [
            dict(k="nombre", label="Nombre", valor=m.nombre if m else ""),
            dict(k="apellido", label="Apellido", valor=m.apellido if m else ""),
            dict(k="zona", label="Zona", tipo="combo", opciones=nombres, valor=actual),
            dict(k="sueldo", label="Sueldo mensual", valor=f"{float(m.sueldo):.2f}" if m else ""),
            dict(k="activo", label="Activo (puede trabajar e iniciar sesión)", tipo="check",
                 valor=bool(m.activo) if m else True)], ok)

    # ------------------------- ASISTENCIA -------------------------
    def asistencia(self, s):
        titulo(s, "Asistencia").pack(anchor="w")
        fila = ctk.CTkFrame(s, fg_color="transparent")
        fila.pack(anchor="w", pady=(6, 10))
        if not hasattr(self, "fecha_asis"):
            self.fecha_asis = date.today()
        self.e_fecha = entrada(fila, "DD/MM/AAAA", width=150, valor=f"{self.fecha_asis:%d/%m/%Y}")
        self.e_fecha.pack(side="left")
        boton(fila, "Ver día", self.cambiar_dia, oscuro=False).pack(side="left", padx=8)

        registros = {a.id_mesero: a for a in self.db.query(
            "SELECT id_mesero, tipo FROM personal.asistencia WHERE fecha = ?", self.fecha_asis)}
        meseros = self.db.query("SELECT id_mesero, nombre, apellido FROM personal.mesero "
                                "WHERE activo = 1 ORDER BY nombre")
        for m in meseros:
            c = ctk.CTkFrame(s, fg_color=CARD, corner_radius=12)
            c.pack(fill="x", pady=3)
            ctk.CTkLabel(c, text=f"{m.nombre} {m.apellido}", width=200, anchor="w", text_color=INK,
                         font=(F, 14, "bold")).pack(side="left", padx=14, pady=10)
            actual = TIPO_TXT[registros[m.id_mesero].tipo] if m.id_mesero in registros else "Sin registro"
            Chips(c, list(TIPOS), lambda v, m=m: self.marcar(m.id_mesero, v), value=actual).pack(side="left", padx=8)

        titulo(s, "Permisos por aprobar", 18).pack(anchor="w", pady=(24, 6))
        pend = self.db.query("SELECT id_asistencia, fecha, mesero, motivo FROM personal.vw_asistencia "
                             "WHERE estado_permiso = 'pendiente' ORDER BY fecha")
        tabla(s, [("Fecha", 100, "w"), ("Mesero", 180, "w"), ("Motivo", 280, "w")],
              [[fmt_fecha(p.fecha), p.mesero, p.motivo or ""] for p in pend],
              lambda i: [("Aprobar", lambda p=pend[i]: self.resolver_permiso(p, 1), True),
                         ("Rechazar", lambda p=pend[i]: self.resolver_permiso(p, 0), False)]).pack(fill="x")

    def cambiar_dia(self):
        f = parse_fecha(self.e_fecha.get())
        if not f:
            return messagebox.showwarning("Fecha", "Escribe la fecha como DD/MM/AAAA.")
        self.fecha_asis = f
        self.recargar()

    def marcar(self, id_mesero, texto):
        tipo = TIPOS[texto]
        if tipo is None:
            messagebox.showinfo("Asistencia", "Para corregir un registro, elige otro tipo de asistencia.")
            return self.recargar()
        _, error = self.ejecutar("personal.sp_registrar_asistencia", id_mesero, self.fecha_asis, tipo, None)
        if error:
            messagebox.showerror("No se pudo registrar", error)
            self.recargar()

    def resolver_permiso(self, p, aprobar):
        _, error = self.ejecutar("personal.sp_resolver_permiso", p.id_asistencia, aprobar)
        if error:
            messagebox.showerror("Error", error)
        self.recargar()

    # ------------------------- MENÚS -------------------------
    def menus(self, s):
        head = ctk.CTkFrame(s, fg_color="transparent")
        head.pack(fill="x")
        titulo(head, "Menús").pack(side="left")
        boton(head, "+ Nuevo menú", self.nuevo_menu, oscuro=False).pack(side="right")
        ctk.CTkLabel(s, text="El cliente y el mesero solo ven los platillos activos de menús aprobados.",
                     text_color=MUTED).pack(anchor="w", pady=(0, 10))
        menus = self.db.query(
            "SELECT M.id_menu, M.nombre, M.estado, M.vigente_desde, "
            "(SELECT COUNT(*) FROM menu.platillo AS P WHERE P.id_menu = M.id_menu) AS platillos "
            "FROM menu.menu AS M ORDER BY M.id_menu")
        if self.menu_sel not in [m.id_menu for m in menus]:
            self.menu_sel = menus[0].id_menu if menus else None
        tonos = {"aprobado": "verde", "borrador": "ambar", "rechazado": "rojo"}
        for m in menus:
            sel = m.id_menu == self.menu_sel
            c = ctk.CTkFrame(s, fg_color=CARD, corner_radius=14, border_width=2 if sel else 0, border_color=INK)
            c.pack(fill="x", pady=4)
            info = ctk.CTkFrame(c, fg_color="transparent")
            info.pack(side="left", padx=14, pady=10)
            ctk.CTkLabel(info, text=m.nombre, font=(F, 16, "bold"), text_color=INK, anchor="w").pack(anchor="w")
            vig = f" · vigente desde {fmt_fecha(m.vigente_desde)}" if m.vigente_desde else ""
            ctk.CTkLabel(info, text=f"{m.platillos} platillos{vig}", text_color=MUTED).pack(anchor="w")
            etiqueta_estado(c, m.estado.capitalize(), tonos[m.estado]).pack(side="left", padx=10)
            acc = ctk.CTkFrame(c, fg_color="transparent")
            acc.pack(side="right", padx=12)
            boton(acc, "Ver platillos", lambda m=m: self.ver_menu(m.id_menu), oscuro=False, height=32).pack(side="left", padx=3)
            if m.estado != "aprobado":
                boton(acc, "Aprobar", lambda m=m: self.resolver_menu(m, 1), height=32).pack(side="left", padx=3)
            if m.estado != "rechazado":
                boton(acc, "Desaprobar", lambda m=m: self.resolver_menu(m, 0), oscuro=False,
                      height=32).pack(side="left", padx=3)

        if self.menu_sel is None:
            return
        nombre = next(m.nombre for m in menus if m.id_menu == self.menu_sel)
        head2 = ctk.CTkFrame(s, fg_color="transparent")
        head2.pack(fill="x", pady=(22, 6))
        titulo(head2, f"Platillos · {nombre}", 18).pack(side="left")
        boton(head2, "+ Nuevo platillo", lambda: self.editar_platillo(None, menus)).pack(side="right")
        platillos = self.db.query("SELECT id_platillo, id_menu, categoria, nombre, descripcion, precio, activo "
                                  "FROM menu.platillo WHERE id_menu = ? ORDER BY categoria, nombre", self.menu_sel)
        tabla(s, [("Platillo", 280, "w"), ("Categoría", 150, "w"), ("Precio", 90, "e"), ("Estado", 80, "w")],
              [[p.nombre, p.categoria, money(p.precio), "Activo" if p.activo else "Inactivo"] for p in platillos],
              lambda i: [("Editar", lambda p=platillos[i]: self.editar_platillo(p, menus), False)]).pack(fill="x")

        titulo(s, "Cambios de precio", 18).pack(anchor="w", pady=(22, 6))
        hist = self.db.query("SELECT fecha, platillo, precio_anterior, precio_nuevo "
                             "FROM menu.vw_cambios_precio ORDER BY fecha DESC")
        tabla(s, [("Fecha", 130, "w"), ("Platillo", 280, "w"), ("Antes", 100, "e"), ("Ahora", 100, "e")],
              [[fmt_fecha(h.fecha), h.platillo, money(h.precio_anterior), money(h.precio_nuevo)]
               for h in hist]).pack(fill="x")

    def ver_menu(self, id_menu):
        self.menu_sel = id_menu
        self.recargar()

    def nuevo_menu(self):
        def ok(d):
            if not d["nombre"]:
                return "Escribe el nombre del menú."
            r, error = self.ejecutar("menu.sp_crear_menu", d["nombre"])
            if not error:
                self.menu_sel = int(r[0].id_menu)
                self.recargar()
            return error
        FormDialog(self, "Nuevo menú", [dict(k="nombre", label="Nombre del menú")], ok, "Crear")

    def resolver_menu(self, m, aprobar):
        texto = "aprobar" if aprobar else "desaprobar"
        if not messagebox.askyesno("Menú", f"¿Seguro que quieres {texto} «{m.nombre}»?"):
            return
        _, error = self.ejecutar("menu.sp_resolver_menu", m.id_menu, aprobar)
        if error:
            messagebox.showerror("Error", error)
        self.recargar()

    def editar_platillo(self, p, menus):
        nombres = [m.nombre for m in menus]
        actual = next(m.nombre for m in menus if m.id_menu == (p.id_menu if p else self.menu_sel))

        def ok(d):
            if not d["nombre"] or not d["categoria"]:
                return "Escribe nombre y categoría."
            try:
                precio = float(d["precio"].replace(",", "").replace("$", ""))
            except ValueError:
                return "El precio no es válido."
            id_menu = menus[nombres.index(d["menu"])].id_menu
            _, error = self.ejecutar("menu.sp_guardar_platillo", p.id_platillo if p else None, id_menu,
                                     d["categoria"], d["nombre"], d["descripcion"] or None, precio, d["activo"])
            if not error:
                self.recargar()
            return error
        FormDialog(self, "Editar platillo" if p else "Nuevo platillo", [
            dict(k="nombre", label="Nombre", valor=p.nombre if p else ""),
            dict(k="categoria", label="Categoría (ej. Platos Fuertes, Bebidas)", valor=p.categoria if p else ""),
            dict(k="precio", label="Precio", valor=f"{float(p.precio):.2f}" if p else ""),
            dict(k="menu", label="Menú", tipo="combo", opciones=nombres, valor=actual),
            dict(k="descripcion", label="Descripción", tipo="largo", valor=p.descripcion if p else ""),
            dict(k="activo", label="Activo (se puede pedir)", tipo="check", valor=bool(p.activo) if p else True)],
            ok)

    # ------------------------- REPORTES -------------------------
    def reportes(self, s):
        titulo(s, "Reportes").pack(anchor="w")
        if not hasattr(self, "reporte"):
            self.reporte = "Ventas de hoy"
        Chips(s, ["Ventas de hoy", "Ventas históricas", "Platillos", "Asistencia"],
              self.cambiar_reporte, value=self.reporte).pack(anchor="w", pady=(6, 14))
        if self.reporte in ("Ventas de hoy", "Ventas históricas"):
            vista = "personal.vw_ventas_mesero_hoy" if self.reporte == "Ventas de hoy" else "personal.vw_ventas_mesero"
            filas = self.db.query(f"SELECT mesero, zona, ordenes, vendido, propinas FROM {vista} "
                                  "ORDER BY vendido DESC")
            total = sum(float(f.vendido) for f in filas)
            k = ctk.CTkFrame(s, fg_color="transparent")
            k.pack(fill="x", pady=(0, 12))
            stat(k, "Vendido (sin propinas)", money(total), destacado=True).pack(side="left", padx=(0, 8))
            stat(k, "Órdenes", str(sum(f.ordenes for f in filas))).pack(side="left", padx=8)
            stat(k, "Propinas", money(sum(float(f.propinas) for f in filas))).pack(side="left", padx=8)
            n = len(filas)
            hay_ventas = total > 0

            def marca(i):
                if not hay_ventas or n < 2:
                    return None
                return "verde" if i == 0 else ("rojo" if i == n - 1 else None)
            tabla(s, [("#", 30, "e"), ("Mesero", 200, "w"), ("Zona", 80, "w"), ("Órdenes", 80, "e"),
                      ("Vendido", 120, "e"), ("Propinas", 110, "e"), ("", 110, "w")],
                  [[i + 1, f.mesero, f.zona, f.ordenes, money(f.vendido), money(f.propinas),
                    ("Vendió más" if marca(i) == "verde" else "Vendió menos" if marca(i) == "rojo" else "")]
                   for i, f in enumerate(filas)], resaltar=marca).pack(fill="x")
        elif self.reporte == "Platillos":
            filas = self.db.query("SELECT nombre, categoria, vendidos, importe FROM menu.vw_platillos_vendidos "
                                  "ORDER BY vendidos DESC, nombre")
            n = len(filas)
            tabla(s, [("#", 30, "e"), ("Platillo", 300, "w"), ("Categoría", 160, "w"), ("Vendidos", 90, "e"),
                      ("Importe", 120, "e")],
                  [[i + 1, f.nombre, f.categoria, f.vendidos, money(f.importe)] for i, f in enumerate(filas)],
                  resaltar=lambda i: "verde" if i < 3 else ("rojo" if i >= n - 3 else None)).pack(fill="x")
        else:
            filas = self.db.query("SELECT mesero, asistencias, retardos, faltas, permisos_aprobados, "
                                  "permisos_pendientes FROM personal.vw_resumen_asistencia ORDER BY faltas DESC")
            tabla(s, [("Mesero", 200, "w"), ("Asistencias", 90, "e"), ("Retardos", 80, "e"), ("Faltas", 70, "e"),
                      ("Permisos", 80, "e"), ("Por aprobar", 90, "e")],
                  [[f.mesero, f.asistencias, f.retardos, f.faltas, f.permisos_aprobados, f.permisos_pendientes]
                   for f in filas], resaltar=lambda i: "rojo" if filas[i].faltas else None).pack(fill="x")
            titulo(s, "Detalle", 18).pack(anchor="w", pady=(22, 6))
            det = self.db.query("SELECT TOP 40 fecha, mesero, tipo, motivo, estado_permiso "
                                "FROM personal.vw_asistencia WHERE tipo <> 'asistio' ORDER BY fecha DESC")
            tabla(s, [("Fecha", 100, "w"), ("Mesero", 180, "w"), ("Tipo", 80, "w"), ("Motivo", 240, "w"),
                      ("Permiso", 90, "w")],
                  [[fmt_fecha(d.fecha), d.mesero, TIPO_TXT[d.tipo], d.motivo or "",
                    (d.estado_permiso or "").capitalize()] for d in det]).pack(fill="x")

    def cambiar_reporte(self, v):
        self.reporte = v
        self.recargar()

    # ------------------------- RECIBOS -------------------------
    def recibos(self, s):
        """Recibos de todos los meseros (vista pedidos.vw_recibos), con filtro por mesero."""
        titulo(s, "Recibos").pack(anchor="w")
        ctk.CTkLabel(s, text="Todas las cuentas cobradas por los meseros. Elige un mesero para ver solo las suyas.",
                     text_color=MUTED).pack(anchor="w", pady=(0, 8))
        # Todos los meseros (aunque todavía no tengan recibos)
        meseros = [m.mesero for m in self.db.query(
            "SELECT nombre + ' ' + apellido AS mesero FROM personal.mesero ORDER BY nombre, apellido")]
        opciones = ["Todos"] + meseros
        # La primera vez (o si ese mesero ya no existe) se muestran todos
        self.filtro_mesero = getattr(self, "filtro_mesero", "Todos")
        if self.filtro_mesero not in opciones:
            self.filtro_mesero = "Todos"
        Chips(s, opciones, self.cambiar_filtro_mesero, value=self.filtro_mesero).pack(anchor="w", pady=(0, 12))
        sql = ("SELECT id_cuenta, id_orden, folio, fecha, numero_mesa, mesero, cliente, subtotal, descuento_pct, "
               "monto_descuento, propina_pct, monto_propina, total, forma_pago, recibido, cambio, ultimos4, "
               "tiene_factura FROM pedidos.vw_recibos")
        if self.filtro_mesero == "Todos":
            filas = self.db.query(sql + " ORDER BY fecha DESC")
        else:
            filas = self.db.query(sql + " WHERE mesero = ? ORDER BY fecha DESC", self.filtro_mesero)
        k = ctk.CTkFrame(s, fg_color="transparent")
        k.pack(fill="x", pady=(0, 12))
        stat(k, "Recibos", str(len(filas))).pack(side="left", padx=(0, 8))
        stat(k, "Propinas", money(sum(float(r.monto_propina) for r in filas))).pack(side="left", padx=8)
        stat(k, "Total cobrado", money(sum(float(r.total) for r in filas)), destacado=True).pack(side="left", padx=8)
        tabla(s, [("Fecha", 120, "w"), ("Recibo", 60, "w"), ("Mesa", 60, "w"), ("Mesero", 140, "w"),
                  ("Cliente", 140, "w"), ("Pago", 110, "w"), ("Total", 90, "e")],
              [[fmt_fecha(r.fecha), r.folio, f"Mesa {r.numero_mesa}", r.mesero, r.cliente,
                f"Tarjeta ****{r.ultimos4}" if r.ultimos4 else r.forma_pago, money(r.total)] for r in filas],
              lambda i: [("Ver recibo", lambda r=filas[i]: self.ver_recibo(r), True)]).pack(fill="x")

    def cambiar_filtro_mesero(self, v):
        self.filtro_mesero = v
        self.recargar()

    def ver_recibo(self, r):
        try:
            ReceiptWindow(self, datos_recibo(self.db, r, directo=True))
        except pyodbc.Error as e:
            messagebox.showerror("Error", err_msg(e))

    # ------------------------- CAJA -------------------------
    def caja(self, s):
        titulo(s, "Corte de caja").pack(anchor="w")
        ctk.CTkLabel(s, text="Lo cobrado que todavía no entra a un corte. Al hacer el corte, esas cuentas quedan "
                             "cerradas y el total ya no cambia.", text_color=MUTED).pack(anchor="w", pady=(0, 12))
        c = self.db.query("SELECT num_ordenes, total_efectivo, total_tarjeta, total_propinas, total "
                          "FROM pedidos.vw_corte_dia")[0]
        k = ctk.CTkFrame(s, fg_color="transparent")
        k.pack(fill="x")
        stat(k, "Total cobrado", money(c.total), destacado=True).pack(side="left", padx=(0, 8))
        stat(k, "Efectivo", money(c.total_efectivo)).pack(side="left", padx=8)
        stat(k, "Tarjeta", money(c.total_tarjeta)).pack(side="left", padx=8)
        stat(k, "Propinas", money(c.total_propinas)).pack(side="left", padx=8)
        stat(k, "Órdenes", str(c.num_ordenes)).pack(side="left", padx=8)
        boton(s, "Hacer corte de caja", self.hacer_corte, height=48, width=260, corner_radius=8,
              font=(F, 15, "bold")).pack(anchor="w", pady=16)

        titulo(s, "Cortes anteriores", 18).pack(anchor="w", pady=(10, 6))
        cortes = self.db.query("SELECT fecha, gerente, num_ordenes, total_efectivo, total_tarjeta, total_propinas, "
                               "total FROM pedidos.vw_cortes ORDER BY fecha DESC")
        tabla(s, [("Fecha", 100, "w"), ("Gerente", 160, "w"), ("Órdenes", 70, "e"), ("Efectivo", 110, "e"),
                  ("Tarjeta", 110, "e"), ("Propinas", 100, "e"), ("Total", 120, "e")],
              [[fmt_fecha(x.fecha), x.gerente, x.num_ordenes, money(x.total_efectivo), money(x.total_tarjeta),
                money(x.total_propinas), money(x.total)] for x in cortes]).pack(fill="x")

    def hacer_corte(self):
        if not messagebox.askyesno("Corte de caja", "¿Cerrar la caja con lo cobrado hasta ahorita?"):
            return
        r, error = self.ejecutar("pedidos.sp_corte_caja")
        if error:
            return messagebox.showerror("No se pudo hacer el corte", error)
        x = r[0]
        messagebox.showinfo("Corte realizado", f"Órdenes: {x.num_ordenes}\nEfectivo: {money(x.total_efectivo)}\n"
                                               f"Tarjeta: {money(x.total_tarjeta)}\nTotal: {money(x.total)}")
        self.recargar()
