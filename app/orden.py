"""Pantalla de la orden: menú a la izquierda y 'Tu orden' a la derecha para el mesero;
para el cliente muestra únicamente el menú con botón de actualizar."""
from datetime import datetime
from tkinter import messagebox

import customtkinter as ctk
import pyodbc

from db import err_msg
from ui import (CARD, CHIP, DESCUENTOS, EMOJI_FONT, F, GREEN, INK, MUTED, PROPINAS, Chips,
                PayDialog, ReceiptWindow, boton, emoji, entrada, limpiar, money, titulo)


def cargar_menu(db):
    """Solo platillos activos de menús aprobados (vista menu.vw_menu_aprobado)."""
    return db.query("SELECT id_platillo, categoria, nombre, descripcion, precio "
                    "FROM menu.vw_menu_aprobado ORDER BY id_platillo")


def obtener_estado_pago_orden(db, id_orden):
    """Consulta si la orden ya cuenta con un pago registrado en pedidos.cuenta."""
    try:
        rows = db.query(
            "SELECT TOP 1 C.id_cuenta, C.total, C.monto_recibido, C.ultimos4, FP.nombre AS forma_pago "
            "FROM pedidos.cuenta AS C "
            "LEFT JOIN pedidos.forma_pago AS FP ON FP.id_forma_pago = C.id_forma_pago "
            "WHERE C.id_orden = ? ORDER BY C.id_cuenta DESC",
            id_orden,
        )
        if rows:
            r = rows[0]
            forma = getattr(r, "forma_pago", None) or ""
            ult4 = getattr(r, "ultimos4", None)
            detalle = f"{forma} ****{ult4}" if forma.lower() == "tarjeta" and ult4 else (forma or "Pagada")
            recibido = getattr(r, "monto_recibido", None)
            total = float(getattr(r, "total", 0) or 0)
            cambio = max(0.0, float(recibido) - total) if recibido is not None else None
            return {
                "pagada": True,
                "forma": forma,
                "detalle": detalle,
                "total": total,
                "recibido": float(recibido) if recibido is not None else None,
                "cambio": cambio,
            }
    except pyodbc.Error:
        pass
    return {"pagada": False}


class OrdenView(ctk.CTkFrame):
    """orden: fila con id_orden (y id_cliente si lo trae)
    mesa: número de mesa · mesero: nombre para el recibo
    puede_descontar: True para mesero (puede editar/cobrar), False para cliente (solo menú)
    al_terminar(): se llama después de cobrar, pagar o cancelar"""
    def __init__(self, master, db, orden, mesa, mesero, puede_descontar, al_terminar, subtitulo="",
                 on_actualizar=None):
        super().__init__(master, fg_color="transparent")
        self.db, self.orden, self.mesa, self.mesero = db, orden, mesa, mesero
        self.puede_descontar, self.al_terminar = puede_descontar, al_terminar
        self.on_actualizar = on_actualizar
        self.pct = self.desc = 0
        self.lineas, self.q = [], ""
        self.platillos = cargar_menu(db)
        self.grid_columnconfigure(0, weight=1)
        self.grid_rowconfigure(0, weight=1)

        # ---- menú ----
        menu = ctk.CTkFrame(self, fg_color="transparent")
        menu.grid(row=0, column=0, sticky="nsew", padx=(0, 14 if puede_descontar else 0))
        head = ctk.CTkFrame(menu, fg_color="transparent")
        head.pack(fill="x")
        titulo(head, f"Mesa {mesa}", 26).pack(side="left")
        if subtitulo:
            ctk.CTkLabel(head, text=subtitulo, text_color=MUTED).pack(side="left", padx=12, pady=(8, 0))

        self.search = entrada(head, "🔍  Buscar platillos", width=260)
        self.search.configure(corner_radius=21)
        self.search.pack(side="right")
        self.search.bind("<KeyRelease>", self.on_search)

        if not puede_descontar:
            boton(head, "Actualizar", self.actualizar_menu, oscuro=False, height=38,
                  corner_radius=19).pack(side="right", padx=(0, 8))

        cats = list(dict.fromkeys(p.categoria for p in self.platillos)) or ["Sin platillos"]
        self.cat = cats[0]
        Chips(menu, cats, self.set_cat, value=self.cat).pack(anchor="w", pady=10)
        self.menu_list = ctk.CTkScrollableFrame(menu, fg_color="transparent")
        self.menu_list.pack(fill="both", expand=True)
        self.menu_list.grid_columnconfigure((0, 1), weight=1, uniform="col")
        self.draw_menu()

        # La interfaz del cliente solo muestra el menú
        if not puede_descontar:
            return

        # ---- carrito (solo mesero) ----
        cart = ctk.CTkFrame(self, fg_color=CARD, corner_radius=18, width=360)
        cart.grid(row=0, column=1, sticky="ns")
        cart.pack_propagate(False)
        titulo(cart, "Tu orden", 22).pack(anchor="w", padx=20, pady=(18, 0))
        ctk.CTkLabel(cart, text=f"Mesa {mesa} · Orden #{orden.id_orden}", text_color=MUTED).pack(anchor="w", padx=20)

        self.banner_pago = ctk.CTkFrame(cart, fg_color="#d9f7e8", corner_radius=12)
        self.lbl_pago = ctk.CTkLabel(self.banner_pago, text="", text_color="#047857",
                                     font=(F, 12, "bold"), wraplength=310, justify="left")
        self.lbl_pago.pack(padx=12, pady=8, anchor="w")

        self.lines = ctk.CTkScrollableFrame(cart, fg_color="transparent")
        self.lines.pack(fill="both", expand=True, padx=8, pady=6)

        if puede_descontar:
            ctk.CTkLabel(cart, text="Descuento (opcional, máx. 10%)", text_color=MUTED).pack(anchor="w", padx=20)
            Chips(cart, list(DESCUENTOS), self.set_desc).pack(anchor="w", padx=17, pady=(2, 8))
        ctk.CTkLabel(cart, text="Propina (opcional)", text_color=MUTED).pack(anchor="w", padx=20)
        Chips(cart, list(PROPINAS), self.set_tip).pack(anchor="w", padx=17, pady=(2, 8))

        self.l_sub, self.r_sub = self.summary_row(cart, "Subtotal")
        self.l_dsc, self.r_dsc = self.summary_row(cart, "Descuento")
        self.l_tip, self.r_tip = self.summary_row(cart, "Propina")
        self.l_tot, self.r_tot = self.summary_row(cart, "Total", bold=True)
        self.btn_cobrar = boton(cart, "Cobrar", self.cobrar_click, height=52, corner_radius=8,
                                font=(F, 16, "bold"))
        self.btn_cobrar.pack(fill="x", padx=20, pady=(10, 4))
        self.btn_cancelar = ctk.CTkButton(cart, text="Liberar mesa (orden vacía)", fg_color="transparent",
                                          text_color=MUTED, hover_color=CHIP, height=26,
                                          command=self.cancelar)
        self.btn_cancelar.pack(pady=(0, 12))
        self.refresh_order()

    def actualizar_menu(self):
        try:
            self.platillos = cargar_menu(self.db)
        except pyodbc.Error as e:
            return messagebox.showerror("Error", err_msg(e))
        cats = list(dict.fromkeys(p.categoria for p in self.platillos)) or ["Sin platillos"]
        if self.cat not in cats:
            self.cat = cats[0]
        self.draw_menu()
        if callable(self.on_actualizar):
            self.on_actualizar()

    def summary_row(self, parent, text, bold=False):
        f = ctk.CTkFrame(parent, fg_color="transparent")
        f.pack(fill="x", padx=20, pady=1)
        font = (F, 20 if bold else 13, "bold" if bold else "normal")
        left = ctk.CTkLabel(f, text=text, font=font, text_color=INK if bold else MUTED)
        left.pack(side="left")
        right = ctk.CTkLabel(f, text="", font=font, text_color=INK)
        right.pack(side="right")
        return left, right

    # ---- menú ----
    def set_cat(self, v):
        self.cat = v
        self.draw_menu()

    def on_search(self, _=None):
        self.q = self.search.get().strip().lower()
        self.draw_menu()

    def draw_menu(self):
        limpiar(self.menu_list)
        items = [p for p in self.platillos
                 if self.q in p.nombre.lower() and (self.q or p.categoria == self.cat)]
        if not items:
            ctk.CTkLabel(self.menu_list, text="Sin resultados", text_color=MUTED).grid(row=0, column=0, pady=30)
        for i, p in enumerate(items):
            card = ctk.CTkFrame(self.menu_list, fg_color=CARD, corner_radius=14)
            card.grid(row=i // 2, column=i % 2, padx=5, pady=5, sticky="nsew")
            ctk.CTkLabel(card, text=emoji(p.nombre), font=(EMOJI_FONT, 30), width=64, height=64,
                         fg_color="#f3f3f3", corner_radius=12).pack(side="left", padx=10, pady=10)
            info = ctk.CTkFrame(card, fg_color="transparent")
            info.pack(side="left", fill="both", expand=True, pady=8)
            ctk.CTkLabel(info, text=p.nombre, font=(F, 13, "bold"), text_color=INK, anchor="w",
                         wraplength=165, justify="left").pack(fill="x")
            ctk.CTkLabel(info, text=money(p.precio), font=(F, 13), text_color=INK, anchor="w").pack(fill="x")
            ctk.CTkLabel(info, text=(p.descripcion or "")[:48] + "…", font=(F, 11), text_color=MUTED,
                         anchor="w", wraplength=165, justify="left").pack(fill="x")
            if self.puede_descontar:
                ctk.CTkButton(card, text="＋", width=36, height=36, corner_radius=18, fg_color=CHIP,
                              text_color=INK, hover_color=GREEN, font=(F, 16, "bold"),
                              command=lambda pid=p.id_platillo: self.cambiar(pid, 1)).pack(side="right", padx=10)

    # ---- orden ----
    def cambiar(self, pid, delta):
        """delta>0 agrega, delta<0 quita (el procedimiento borra el platillo al llegar a 0)."""
        try:
            if delta > 0:
                self.db.call("pedidos.sp_agregar_platillo", self.orden.id_orden, pid, delta)
            else:
                self.db.call("pedidos.sp_quitar_platillo", self.orden.id_orden, pid, -delta)
        except pyodbc.Error as e:
            return messagebox.showerror("Error", err_msg(e))
        self.refresh_order()

    def refresh_order(self):
        self.lineas = self.db.call("pedidos.sp_detalle_orden", self.orden.id_orden)
        limpiar(self.lines)
        if not self.lineas:
            ctk.CTkLabel(self.lines, text="Aún no hay platillos.\nToca ＋ para agregar.", text_color=MUTED).pack(pady=40)
        for l in self.lineas:
            row = ctk.CTkFrame(self.lines, fg_color="transparent")
            row.pack(fill="x", pady=6, padx=6)
            ctk.CTkLabel(row, text=emoji(l.nombre), font=(EMOJI_FONT, 22)).pack(side="left", padx=(0, 8))
            info = ctk.CTkFrame(row, fg_color="transparent")
            info.pack(side="left", fill="x", expand=True)
            ctk.CTkLabel(info, text=l.nombre, font=(F, 13, "bold"), text_color=INK, anchor="w",
                         wraplength=130, justify="left").pack(fill="x")
            ctk.CTkLabel(info, text=money(l.importe), text_color=MUTED, anchor="w").pack(fill="x")
            step = ctk.CTkFrame(row, fg_color=CHIP, corner_radius=18)
            step.pack(side="right")
            ctk.CTkButton(step, text="🗑" if l.cantidad == 1 else "−", width=30, height=30, corner_radius=15,
                          fg_color="transparent", text_color=INK, hover_color="#dddddd",
                          command=lambda i=l.id_platillo: self.cambiar(i, -1)).pack(side="left", padx=2, pady=2)
            ctk.CTkLabel(step, text=str(l.cantidad), width=22, text_color=INK,
                         font=(F, 13, "bold")).pack(side="left")
            ctk.CTkButton(step, text="＋", width=30, height=30, corner_radius=15, fg_color="transparent",
                          text_color=INK, hover_color="#dddddd",
                          command=lambda i=l.id_platillo: self.cambiar(i, 1)).pack(side="left", padx=2, pady=2)
        self.btn_cancelar.configure(state="normal" if not self.lineas else "disabled")
        self.update_totals()

        estado = obtener_estado_pago_orden(self.db, self.orden.id_orden)
        if estado["pagada"]:
            if estado["forma"].lower() == "tarjeta":
                msg = f"El cliente ya pagó con tarjeta ({estado['detalle']})."
            elif estado["cambio"] is not None and estado["cambio"] > 0:
                msg = (f"El cliente ya pagó en efectivo "
                       f"(recibido {money(estado['recibido'])}) · Dar cambio: {money(estado['cambio'])}.")
            else:
                msg = f"El cliente ya pagó en {estado['detalle'].lower()}."
            self.lbl_pago.configure(text=msg)
            self.banner_pago.pack(fill="x", padx=20, pady=(8, 2), before=self.lines)
            self.btn_cobrar.configure(text="Cerrar mesa (ya pagada)", command=self.al_terminar)
        else:
            self.banner_pago.pack_forget()
            self.btn_cobrar.configure(command=self.cobrar_click)

    def set_tip(self, v):
        self.pct = PROPINAS[v]
        self.update_totals()

    def set_desc(self, v):
        self.desc = DESCUENTOS[v]
        self.update_totals()

    def totals(self):
        """Descuento y propina se calculan sobre el subtotal (igual que en sp_cobrar)."""
        sub = sum(float(l.importe) for l in self.lineas)
        dsc = round(sub * self.desc / 100, 2)
        tip = round(sub * self.pct / 100, 2)
        return sub, dsc, tip, sub - dsc + tip

    def update_totals(self):
        sub, dsc, tip, tot = self.totals()
        self.r_sub.configure(text=money(sub))
        self.l_dsc.configure(text=f"Descuento ({self.desc}%)")
        self.r_dsc.configure(text="-" + money(dsc))
        self.l_tip.configure(text=f"Propina ({self.pct}%)")
        self.r_tip.configure(text=money(tip))
        self.r_tot.configure(text=money(tot))
        self.btn_cobrar.configure(text=f"Cobrar · {money(tot)}")

    def cancelar(self):
        if not messagebox.askyesno("Liberar mesa", "¿Cancelar esta orden vacía y dejar la mesa libre?"):
            return
        try:
            self.db.call("pedidos.sp_cancelar_orden", self.orden.id_orden)
        except pyodbc.Error as e:
            return messagebox.showerror("No se pudo cancelar", err_msg(e))
        self.al_terminar()

    # ---- cobro ----
    def cobrar_click(self):
        if not self.lineas:
            return messagebox.showwarning("Orden vacía", "Agrega al menos un platillo antes de cobrar.")
        PayDialog(self, self.totals()[3], self.cobrar)

    def cobrar(self, forma_id, detalle, recibido, ultimos4):
        lineas = list(self.lineas)
        try:
            t = self.db.call("pedidos.sp_cobrar", self.orden.id_orden, self.pct, self.desc,
                             forma_id, recibido, ultimos4)[0]
        except pyodbc.Error as e:
            return messagebox.showerror("No se pudo cobrar", err_msg(e))
        db, master = self.db, self.winfo_toplevel()
        tiene_cliente = getattr(self.orden, "id_cliente", None) is not None
        datos = {"cuenta": t, "lineas": lineas, "detalle": detalle, "recibido": recibido,
                 "fecha": f"{datetime.now():%d/%m/%Y %H:%M}", "mesa": self.mesa, "mesero": self.mesero,
                 "on_factura": (lambda uso: pedir_factura(db, t.id_cuenta, uso)) if tiene_cliente else None}
        self.al_terminar()
        ReceiptWindow(master, datos)


def pedir_factura(db, id_cuenta, uso):
    """Regresa (fila_factura, None) o (None, texto_error)."""
    try:
        return db.call("pedidos.sp_solicitar_factura", id_cuenta, uso)[0], None
    except pyodbc.Error as e:
        return None, err_msg(e)