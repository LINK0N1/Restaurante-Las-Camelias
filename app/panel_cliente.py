"""Panel del cliente: ver menú con botón actualizar, reservar, ver/cancelar reservaciones,
llegar a su mesa, pagar su cuenta, ver sus recibos, pedir factura y actualizar sus datos."""
from datetime import date, datetime, time
from types import SimpleNamespace
from tkinter import messagebox

import customtkinter as ctk
import pyodbc

from db import err_msg
from orden import OrdenView, pedir_factura
from ui import (CARD, CHIP, EMOJI_FONT, F, INK, MUTED, PROPINAS, RED, Chips, PayDialog,
                ReceiptWindow, TopBar, boton, emoji, entrada, fmt_fecha, limpiar, money,
                parse_fecha, tabla, titulo)

HORAS = [f"{h:02d}:{m:02d}" for h in range(13, 23) for m in (0, 30)]
SECCIONES = ["Mi mesa", "Reservar", "Mis reservaciones", "Mis consumos", "Mis datos"]


class PanelCliente(ctk.CTkFrame):
    def __init__(self, app):
        super().__init__(app, fg_color="transparent")
        self.app, self.db, self.yo = app, app.db, app.yo
        self.pct_propina = 0
        self.lineas_cuenta = []
        TopBar(self, app, "Cliente").pack(fill="x")
        nav = ctk.CTkFrame(self, fg_color="transparent")
        nav.pack(fill="x", padx=20, pady=(14, 0))
        self.chips = Chips(nav, SECCIONES, self.ir)
        self.chips.pack(side="left")
        self.work = ctk.CTkFrame(self, fg_color="transparent")
        self.work.pack(fill="both", expand=True, padx=20, pady=14)
        self.ir("Mi mesa")

    def ir(self, seccion):
        self.chips.select(seccion, notify=False)
        limpiar(self.work)
        {"Mi mesa": self.mi_mesa, "Reservar": self.reservar, "Mis reservaciones": self.reservaciones,
         "Mis consumos": self.consumos, "Mis datos": self.datos}[seccion]()

    def scroll(self):
        s = ctk.CTkScrollableFrame(self.work, fg_color="transparent")
        s.pack(fill="both", expand=True)
        return s

    # ------------------------- MI MESA -------------------------
    def mi_mesa(self):
        orden = self.db.call("pedidos.sp_mi_orden")
        if orden:
            o = orden[0]
            datos = SimpleNamespace(id_orden=o.id_orden, id_cliente=self.yo.id)
            self.work.grid_columnconfigure(0, weight=1)
            self.work.grid_rowconfigure(0, weight=1)

            OrdenView(self.work, self.db, datos, o.numero_mesa, o.mesero, False,
                      lambda: self.ir("Mis consumos"), f"Te atiende {o.mesero}",
                      on_actualizar=self.refrescar_cuenta_cliente).grid(row=0, column=0, sticky="nsew")

            self.cuenta_box = ctk.CTkFrame(self.work, fg_color=CARD, corner_radius=18, width=360)
            self.cuenta_box.grid(row=0, column=1, sticky="ns")
            self.cuenta_box.pack_propagate(False)
            self.orden_activa = datos
            self.mesa_activa = o.numero_mesa
            self.mesero_activo = o.mesero
            self.pct_propina = 0
            self.construir_panel_cuenta()
            return

        s = self.scroll()
        titulo(s, "¿Ya estás en el restaurante?").pack(anchor="w")
        ctk.CTkLabel(s, text="Elige una mesa libre para empezar desde aquí.", text_color=MUTED).pack(anchor="w")

        hoy = date.today()
        mias = [r for r in self.db.call("reservaciones.sp_mis_reservaciones")
                if r.estado in ("pendiente", "confirmada") and r.fecha_hora.date() == hoy]
        self.reserva_hoy = mias[0] if mias else None
        if self.reserva_hoy:
            r = self.reserva_hoy
            c = ctk.CTkFrame(s, fg_color="#fff4d6", corner_radius=14)
            c.pack(fill="x", pady=(14, 0))
            ctk.CTkLabel(c, text=f"Tienes reservación hoy a las {r.fecha_hora:%H:%M} para {r.num_personas} personas. "
                                 "Elige tu mesa:", text_color="#a16207", font=(F, 14, "bold")).pack(side="left", padx=16, pady=14)

        fila = ctk.CTkFrame(s, fg_color="transparent")
        fila.pack(anchor="w", pady=(16, 8))
        ctk.CTkLabel(fila, text="¿Cuántas personas?", text_color=MUTED).pack(side="left", padx=(0, 8))
        self.personas = entrada(fila, "Personas", width=110,
                                valor=str(self.reserva_hoy.num_personas) if self.reserva_hoy else "2")
        self.personas.pack(side="left")

        grid = ctk.CTkFrame(s, fg_color="transparent")
        grid.pack(fill="x")
        libres = self.db.call("pedidos.sp_mesas_libres")
        if not libres:
            ctk.CTkLabel(grid, text="No hay mesas libres en este momento.", text_color=MUTED).pack(pady=20)
        for i, m in enumerate(libres):
            c = ctk.CTkFrame(grid, fg_color=CARD, corner_radius=14)
            c.grid(row=i // 4, column=i % 4, padx=5, pady=5, sticky="nsew")
            ctk.CTkLabel(c, text=f"Mesa {m.numero_mesa}", font=(F, 17, "bold"), text_color=INK).pack(anchor="w", padx=14, pady=(10, 0))
            ctk.CTkLabel(c, text=f"Zona {m.zona} · 👥 {m.capacidad}", text_color=MUTED).pack(anchor="w", padx=14)
            boton(c, "Sentarme aquí", lambda m=m: self.llegar(m.id_mesa), oscuro=False,
                  height=32, width=180).pack(padx=14, pady=10)

    def construir_panel_cuenta(self):
        limpiar(self.cuenta_box)
        titulo(self.cuenta_box, "Tu cuenta", 22).pack(anchor="w", padx=20, pady=(18, 0))
        ctk.CTkLabel(self.cuenta_box, text=f"Mesa {self.mesa_activa} · Orden #{self.orden_activa.id_orden}",
                     text_color=MUTED).pack(anchor="w", padx=20)

        self.c_lines = ctk.CTkScrollableFrame(self.cuenta_box, fg_color="transparent")
        self.c_lines.pack(fill="both", expand=True, padx=8, pady=6)

        ctk.CTkLabel(self.cuenta_box, text="Propina (opcional)", text_color=MUTED).pack(anchor="w", padx=20)
        Chips(self.cuenta_box, list(PROPINAS), self.set_propina_cliente).pack(anchor="w", padx=17, pady=(2, 8))

        self.c_sub, self.c_r_sub = self.fila_resumen_cliente("Subtotal")
        self.c_tip, self.c_r_tip = self.fila_resumen_cliente("Propina")
        self.c_tot, self.c_r_tot = self.fila_resumen_cliente("Total", bold=True)

        self.btn_pagar = boton(self.cuenta_box, "Pagar cuenta", self.pagar_cuenta_click,
                               height=52, corner_radius=8, font=(F, 16, "bold"))
        self.btn_pagar.pack(fill="x", padx=20, pady=(10, 16))
        self.refrescar_cuenta_cliente()

    def fila_resumen_cliente(self, text, bold=False):
        f = ctk.CTkFrame(self.cuenta_box, fg_color="transparent")
        f.pack(fill="x", padx=20, pady=1)
        font = (F, 20 if bold else 13, "bold" if bold else "normal")
        left = ctk.CTkLabel(f, text=text, font=font, text_color=INK if bold else MUTED)
        left.pack(side="left")
        right = ctk.CTkLabel(f, text="", font=font, text_color=INK)
        right.pack(side="right")
        return left, right

    def refrescar_cuenta_cliente(self):
        if not hasattr(self, "c_lines") or not self.c_lines.winfo_exists():
            return
        try:
            self.lineas_cuenta = self.db.call("pedidos.sp_detalle_orden", self.orden_activa.id_orden)
        except pyodbc.Error as e:
            return messagebox.showerror("Error", err_msg(e))
        limpiar(self.c_lines)
        if not self.lineas_cuenta:
            ctk.CTkLabel(self.c_lines, text="Aún no hay consumos en tu cuenta.\nToca Actualizar cuando ordene tu mesero.",
                         text_color=MUTED).pack(pady=40)
        for l in self.lineas_cuenta:
            row = ctk.CTkFrame(self.c_lines, fg_color="transparent")
            row.pack(fill="x", pady=6, padx=6)
            ctk.CTkLabel(row, text=emoji(l.nombre), font=(EMOJI_FONT, 22)).pack(side="left", padx=(0, 8))
            info = ctk.CTkFrame(row, fg_color="transparent")
            info.pack(side="left", fill="x", expand=True)
            ctk.CTkLabel(info, text=l.nombre, font=(F, 13, "bold"), text_color=INK, anchor="w",
                         wraplength=160, justify="left").pack(fill="x")
            ctk.CTkLabel(info, text=f"{l.cantidad} × · {money(l.importe)}", text_color=MUTED, anchor="w").pack(fill="x")
        self.actualizar_totales_cliente()

    def set_propina_cliente(self, v):
        self.pct_propina = PROPINAS[v]
        self.actualizar_totales_cliente()

    def totales_cliente(self):
        sub = sum(float(l.importe) for l in self.lineas_cuenta)
        tip = round(sub * self.pct_propina / 100, 2)
        return sub, tip, sub + tip

    def actualizar_totales_cliente(self):
        sub, tip, tot = self.totales_cliente()
        self.c_r_sub.configure(text=money(sub))
        self.c_tip.configure(text=f"Propina ({self.pct_propina}%)")
        self.c_r_tip.configure(text=money(tip))
        self.c_r_tot.configure(text=money(tot))
        self.btn_pagar.configure(text=f"Pagar · {money(tot)}")

    def pagar_cuenta_click(self):
        if not self.lineas_cuenta:
            return messagebox.showwarning("Cuenta vacía", "Aún no hay platillos en tu cuenta para pagar.")
        PayDialog(self, self.totales_cliente()[2], self.ejecutar_pago_cliente)

    def ejecutar_pago_cliente(self, forma_id, detalle, recibido, ultimos4):
        lineas = list(self.lineas_cuenta)
        try:
            t = self.db.call("pedidos.sp_cobrar", self.orden_activa.id_orden, self.pct_propina, 0,
                             forma_id, recibido, ultimos4)[0]
        except pyodbc.Error as e:
            return messagebox.showerror("No se pudo pagar", err_msg(e))
        db, master = self.db, self.winfo_toplevel()
        datos = {"cuenta": t, "lineas": lineas, "detalle": detalle, "recibido": recibido,
                 "fecha": f"{datetime.now():%d/%m/%Y %H:%M}", "mesa": self.mesa_activa,
                 "mesero": self.mesero_activo,
                 "on_factura": lambda uso: pedir_factura(db, t.id_cuenta, uso)}
        self.ir("Mis consumos")
        ReceiptWindow(master, datos)

    def llegar(self, id_mesa):
        try:
            personas = int(self.personas.get())
            assert personas > 0
        except (ValueError, AssertionError):
            return messagebox.showwarning("Dato inválido", "Escribe cuántas personas son.")
        id_res = self.reserva_hoy.id_reservacion if self.reserva_hoy else None
        try:
            self.db.call("pedidos.sp_abrir_mesa", id_mesa, personas, id_res)
        except pyodbc.Error as e:
            return messagebox.showerror("No se pudo abrir la mesa", err_msg(e))
        self.ir("Mi mesa")

    # ------------------------- RESERVAR -------------------------
    def reservar(self):
        s = self.scroll()
        titulo(s, "Reservar una mesa").pack(anchor="w")
        form = ctk.CTkFrame(s, fg_color=CARD, corner_radius=14)
        form.pack(fill="x", pady=12)
        self.r_fecha = entrada(form, "Fecha (DD/MM/AAAA)", width=180, valor=f"{date.today():%d/%m/%Y}")
        self.r_fecha.pack(side="left", padx=(16, 6), pady=14)
        self.r_hora = ctk.CTkComboBox(form, values=HORAS, width=110, height=42, state="readonly",
                                      corner_radius=8, border_width=0, fg_color="#eeeeee", button_color="#eeeeee")
        self.r_hora.set("20:00")
        self.r_hora.pack(side="left", padx=6)
        self.r_personas = entrada(form, "Personas", width=110, valor="2")
        self.r_personas.pack(side="left", padx=6)
        boton(form, "Reservar", self.confirmar_reserva).pack(side="left", padx=10)
        ctk.CTkLabel(s, text="La mesa se elige cuando llegas al restaurante.", text_color=MUTED).pack(anchor="w")
        self.r_err = ctk.CTkLabel(s, text="", text_color=RED)
        self.r_err.pack(anchor="w")

    def leer_reserva(self):
        f = parse_fecha(self.r_fecha.get())
        if not f:
            return None, None, "Escribe la fecha como DD/MM/AAAA."
        try:
            n = int(self.r_personas.get())
            assert n > 0
        except (ValueError, AssertionError):
            return None, None, "Escribe un número de personas válido."
        h, m = map(int, self.r_hora.get().split(":"))
        cuando = datetime.combine(f, time(h, m))
        if cuando <= datetime.now():
            return None, None, "Elige una fecha y hora futura."
        return cuando, n, None

    def confirmar_reserva(self):
        cuando, n, error = self.leer_reserva()
        if error:
            return self.r_err.configure(text=error)
        if not messagebox.askyesno("Confirmar reservación", f"{cuando:%d/%m/%Y} a las {cuando:%H:%M}\n{n} personas"):
            return
        try:
            self.db.call("reservaciones.sp_crear_reservacion", cuando, n)
        except pyodbc.Error as e:
            return messagebox.showerror("No se pudo reservar", err_msg(e))
        messagebox.showinfo("¡Listo!", "Tu reservación quedó confirmada.")
        self.ir("Mis reservaciones")

    # ------------------------- MIS RESERVACIONES -------------------------
    def reservaciones(self):
        s = self.scroll()
        titulo(s, "Mis reservaciones").pack(anchor="w", pady=(0, 10))
        filas_db = self.db.call("reservaciones.sp_mis_reservaciones")
        filas = [[fmt_fecha(r.fecha_hora, False), f"{r.fecha_hora:%H:%M}", r.num_personas,
                  r.estado.capitalize()] for r in filas_db]

        def acciones(i):
            r = filas_db[i]
            if r.estado in ("pendiente", "confirmada") and r.fecha_hora > datetime.now():
                return [("Cancelar", lambda r=r: self.cancelar_reserva(r), False)]
            return []
        tabla(s, [("Fecha", 110, "w"), ("Hora", 70, "w"), ("Personas", 80, "e"), ("Estado", 110, "w")],
              filas, acciones).pack(fill="x")

    def cancelar_reserva(self, r):
        if not messagebox.askyesno("Cancelar", f"¿Cancelar tu reservación del {r.fecha_hora:%d/%m/%Y %H:%M}?"):
            return
        try:
            self.db.call("reservaciones.sp_cancelar_reservacion", r.id_reservacion)
        except pyodbc.Error as e:
            return messagebox.showerror("No se pudo cancelar", err_msg(e))
        self.ir("Mis reservaciones")

    # ------------------------- MIS CONSUMOS -------------------------
    def consumos(self):
        s = self.scroll()
        titulo(s, "Mis consumos").pack(anchor="w")
        ctk.CTkLabel(s, text="Aquí están tus recibos. Si capturaste tu RFC en Mis datos, puedes pedir factura.",
                     text_color=MUTED).pack(anchor="w", pady=(0, 10))
        cuentas = self.db.call("pedidos.sp_mis_consumos")
        filas = [[fmt_fecha(c.fecha), f"Mesa {c.numero_mesa}", c.mesero, money(c.total), c.folio,
                  "Sí" if c.tiene_factura else "No"] for c in cuentas]
        tabla(s, [("Fecha", 130, "w"), ("Mesa", 70, "w"), ("Mesero", 140, "w"), ("Total", 90, "e"),
                  ("Recibo", 70, "w"), ("Factura", 60, "w")], filas,
              lambda i: [("Ver recibo", lambda c=cuentas[i]: self.ver_recibo(c), True)]).pack(fill="x")

    def ver_recibo(self, c):
        lineas = self.db.call("pedidos.sp_detalle_orden", c.id_orden)
        db = self.db
        datos = {"cuenta": c, "lineas": lineas, "detalle": c.forma_pago, "recibido": None,
                 "fecha": fmt_fecha(c.fecha), "mesa": c.numero_mesa, "mesero": c.mesero,
                 "on_factura": None if c.tiene_factura else (lambda uso: pedir_factura(db, c.id_cuenta, uso))}
        ventana = ReceiptWindow(self, datos)
        ventana.bind("<Destroy>", lambda e: self.ir("Mis consumos") if e.widget is ventana else None)

    # ------------------------- MIS DATOS -------------------------
    def datos(self):
        d = self.db.call("reservaciones.sp_mis_datos")[0]
        s = self.scroll()
        titulo(s, f"{d.nombre} {d.apellido}").pack(anchor="w")
        ctk.CTkLabel(s, text="Tus datos de contacto y, si quieres factura, tus datos fiscales.",
                     text_color=MUTED).pack(anchor="w", pady=(0, 12))
        card = ctk.CTkFrame(s, fg_color=CARD, corner_radius=14)
        card.pack(anchor="w")
        campos = [("telefono", "Teléfono", d.telefono), ("email", "Correo", d.email),
                  ("rfc", "RFC", d.rfc), ("razon_social", "Razón social", d.razon_social),
                  ("regimen_fiscal", "Régimen fiscal (3 dígitos, ej. 612)", d.regimen_fiscal),
                  ("cp_fiscal", "C.P. fiscal", d.cp_fiscal)]
        self.campos = {}
        for i, (k, label, val) in enumerate(campos):
            ctk.CTkLabel(card, text=label, text_color=MUTED).grid(row=(i // 2) * 2, column=i % 2, sticky="w",
                                                                 padx=16, pady=(12 if i < 2 else 4, 0))
            e = entrada(card, label, width=300, valor=val)
            e.grid(row=(i // 2) * 2 + 1, column=i % 2, padx=16, pady=(0, 4))
            self.campos[k] = e
        self.d_err = ctk.CTkLabel(card, text="", text_color=RED)
        self.d_err.grid(row=6, column=0, columnspan=2, sticky="w", padx=16)
        boton(card, "Guardar cambios", self.guardar_datos).grid(row=7, column=0, sticky="w", padx=16, pady=(4, 16))

    def guardar_datos(self):
        v = {k: (e.get().strip() or None) for k, e in self.campos.items()}
        if not v["email"]:
            return self.d_err.configure(text="El correo es obligatorio.")
        if v["rfc"] and len(v["rfc"]) not in (12, 13):
            return self.d_err.configure(text="El RFC tiene 12 o 13 caracteres.")
        if v["cp_fiscal"] and (len(v["cp_fiscal"]) != 5 or not v["cp_fiscal"].isdigit()):
            return self.d_err.configure(text="El código postal tiene 5 dígitos.")
        try:
            self.db.call("reservaciones.sp_actualizar_mis_datos", v["telefono"], v["email"],
                         v["rfc"].upper() if v["rfc"] else None, v["razon_social"], v["regimen_fiscal"],
                         v["cp_fiscal"])
        except pyodbc.Error as e:
            return self.d_err.configure(text=err_msg(e))
        self.d_err.configure(text="Datos guardados ✓", text_color="#047857")