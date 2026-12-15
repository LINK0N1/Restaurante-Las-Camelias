"""Panel del cliente: se sienta en una mesa libre (abre mesa) y ve lo que le ha servido su mesero,
ve el menú (con botón Actualizar), reserva, ve o cancela sus reservaciones,
recibe la notificación de su recibo cuando el mesero cobra, consulta su historial de pagos,
pide factura y actualiza sus datos. El cliente NO ordena ni paga: eso lo hace el mesero."""
from datetime import date, datetime, time
from tkinter import messagebox

import customtkinter as ctk
import pyodbc

from db import err_msg
from orden import OrdenView, datos_recibo
from ui import (CARD, EMOJI_FONT, F, INK, MUTED, RED, Chips, ReceiptWindow, TopBar, boton, entrada, fmt_fecha,
                emoji, limpiar, money, parse_fecha, stat, tabla, titulo)

HORAS = [f"{h:02d}:{m:02d}" for h in range(13, 23) for m in (0, 30)]
SECCIONES = ["Mi mesa", "Menú", "Reservar", "Mis reservaciones", "Mis pagos", "Mis datos"]
REVISAR_CADA_MS = 10000          # cada 10 segundos se revisa si el mesero registró un pago


class PanelCliente(ctk.CTkFrame):
    def __init__(self, app):
        super().__init__(app, fg_color="transparent")
        self.app, self.db, self.yo = app, app.db, app.yo
        self.seccion = None
        TopBar(self, app, "Cliente").pack(fill="x")
        nav = ctk.CTkFrame(self, fg_color="transparent")
        nav.pack(fill="x", padx=20, pady=(14, 0))
        self.chips = Chips(nav, SECCIONES, self.ir)
        self.chips.pack(side="left")
        self.work = ctk.CTkFrame(self, fg_color="transparent")
        self.work.pack(fill="both", expand=True, padx=20, pady=14)
        self.ir("Mi mesa")
        self.after(1500, self.revisar_recibos)

    def ir(self, seccion):
        self.seccion = seccion
        self.chips.select(seccion, notify=False)
        limpiar(self.work)
        {"Mi mesa": self.mi_mesa, "Menú": self.menu, "Reservar": self.reservar, "Mis reservaciones": self.reservaciones,
         "Mis pagos": self.pagos, "Mis datos": self.datos}[seccion]()

    def scroll(self):
        s = ctk.CTkScrollableFrame(self.work, fg_color="transparent")
        s.pack(fill="both", expand=True)
        return s

    # ------------------------- NOTIFICACIÓN DE RECIBO -------------------------
    def revisar_recibos(self):
        """Pregunta a la base si el mesero cobró una cuenta de este cliente que aún no ha visto.
        Si hay, abre el recibo como notificación y lo agrega al historial."""
        if not self.winfo_exists():
            return
        try:
            nuevos = self.db.call("pedidos.sp_recibos_nuevos")
        except pyodbc.Error:
            nuevos = []
        for r in nuevos:
            try:
                d = datos_recibo(self.db, r, aviso="¡Tu pago quedó registrado! Este es tu recibo.",
                                 con_factura=True)
            except pyodbc.Error:
                continue
            ReceiptWindow(self.winfo_toplevel(), d)
        if nuevos and self.seccion in ("Mis pagos", "Mi mesa"):
            self.ir(self.seccion)          # al pagar, la mesa queda libre y el recibo entra al historial
        self.after(REVISAR_CADA_MS, self.revisar_recibos)

    # ------------------------- MI MESA -------------------------
    def mi_mesa(self):
        orden = self.db.call("pedidos.sp_mi_orden")
        if orden:
            return self.mesa_abierta(orden[0])

        s = self.scroll()
        titulo(s, "¿Ya estás en el restaurante?").pack(anchor="w")
        ctk.CTkLabel(s, text="Elige una mesa libre para sentarte. Tu mesero toma la orden y te cobra en la mesa.",
                     text_color=MUTED).pack(anchor="w")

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
        boton(fila, "Actualizar", lambda: self.ir("Mi mesa"), oscuro=False, height=38,
              corner_radius=19).pack(side="left", padx=12)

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
            boton(c, "Sentarme aquí", lambda m=m: self.sentarme(m.id_mesa), oscuro=False,
                  height=32, width=180).pack(padx=14, pady=10)

    def sentarme(self, id_mesa):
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

    def mesa_abierta(self, o):
        """El cliente ya está sentado: ve su mesa, quién lo atiende y lo que le han servido (solo ver)."""
        s = self.scroll()
        titulo(s, f"Mesa {o.numero_mesa}").pack(anchor="w")
        ctk.CTkLabel(s, text=f"Te atiende {o.mesero} · Zona {o.zona} · {o.num_personas} personas",
                     text_color=MUTED).pack(anchor="w")
        aviso = ctk.CTkFrame(s, fg_color="#d9f7e8", corner_radius=14)
        aviso.pack(fill="x", pady=(12, 10))
        ctk.CTkLabel(aviso, text="Pídele a tu mesero lo que quieras del menú. Cuando te cobre, "
                                 "aquí te llegará tu recibo.", text_color="#047857",
                     font=(F, 14, "bold")).pack(side="left", padx=16, pady=12)
        boton(aviso, "Actualizar", lambda: self.ir("Mi mesa"), oscuro=False, height=34,
              corner_radius=17).pack(side="right", padx=12)

        titulo(s, "Lo que has pedido", 18).pack(anchor="w", pady=(6, 6))
        try:
            lineas = self.db.call("pedidos.sp_detalle_orden", o.id_orden)
        except pyodbc.Error as e:
            return messagebox.showerror("Error", err_msg(e))
        caja = ctk.CTkFrame(s, fg_color=CARD, corner_radius=14)
        caja.pack(fill="x")
        if not lineas:
            ctk.CTkLabel(caja, text="Aún no hay platillos. Tu mesero los agrega cuando ordenes.",
                         text_color=MUTED).pack(pady=24)
        for l in lineas:
            row = ctk.CTkFrame(caja, fg_color="transparent")
            row.pack(fill="x", padx=14, pady=4)
            ctk.CTkLabel(row, text=emoji(l.nombre), font=(EMOJI_FONT, 20)).pack(side="left", padx=(0, 8))
            ctk.CTkLabel(row, text=f"{l.cantidad} × {l.nombre}", text_color=INK, font=(F, 13)).pack(side="left")
            ctk.CTkLabel(row, text=money(l.importe), text_color=INK, font=(F, 13)).pack(side="right")
        if lineas:
            tot = ctk.CTkFrame(caja, fg_color="transparent")
            tot.pack(fill="x", padx=14, pady=(6, 12))
            ctk.CTkLabel(tot, text="Subtotal (sin propina)", text_color=MUTED, font=(F, 14, "bold")).pack(side="left")
            ctk.CTkLabel(tot, text=money(sum(float(l.importe) for l in lineas)), text_color=INK,
                         font=(F, 18, "bold")).pack(side="right")

    # ------------------------- MENÚ (solo ver) -------------------------
    def menu(self):
        OrdenView(self.work, self.db, None, None, None, False, None,
                  "Tu mesero toma la orden y te cobra en la mesa",
                  titulo_txt="Menú").pack(fill="both", expand=True)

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

    # ------------------------- MIS PAGOS -------------------------
    def pagos(self):
        s = self.scroll()
        titulo(s, "Mis pagos").pack(anchor="w")
        ctk.CTkLabel(s, text="Recibos de lo que te ha cobrado tu mesero. Si capturaste tu RFC en Mis datos, "
                             "puedes pedir factura.", text_color=MUTED).pack(anchor="w", pady=(0, 10))
        cuentas = self.db.call("pedidos.sp_mis_consumos")
        resumen = ctk.CTkFrame(s, fg_color="transparent")
        resumen.pack(fill="x", pady=(0, 12))
        stat(resumen, "Pagos", str(len(cuentas))).pack(side="left", padx=(0, 10))
        stat(resumen, "Total pagado", money(sum(float(c.total) for c in cuentas)), True).pack(side="left")
        filas = [[fmt_fecha(c.fecha), c.folio, f"Mesa {c.numero_mesa}", c.mesero,
                  f"Tarjeta ****{c.ultimos4}" if c.ultimos4 else c.forma_pago, money(c.total),
                  "Sí" if c.tiene_factura else "No"] for c in cuentas]
        tabla(s, [("Fecha", 130, "w"), ("Recibo", 70, "w"), ("Mesa", 70, "w"), ("Mesero", 130, "w"),
                  ("Pago", 120, "w"), ("Total", 90, "e"), ("Factura", 60, "w")], filas,
              lambda i: [("Ver recibo", lambda c=cuentas[i]: self.ver_recibo(c), True)]).pack(fill="x")

    def ver_recibo(self, c):
        try:
            d = datos_recibo(self.db, c, con_factura=True)
        except pyodbc.Error as e:
            return messagebox.showerror("Error", err_msg(e))
        ventana = ReceiptWindow(self, d)
        ventana.bind("<Destroy>", lambda e: self.ir("Mis pagos")
                     if e.widget is ventana and self.winfo_exists() and self.seccion == "Mis pagos" else None)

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