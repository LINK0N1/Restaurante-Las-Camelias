"""Panel del mesero: sus mesas (libre / reservada / ocupada), abrir mesa, tomar la orden y cobrar.
También puede pedir permiso para faltar un día."""
from datetime import date
from tkinter import messagebox

import customtkinter as ctk
import pyodbc

from db import err_msg
from orden import OrdenView
from ui import (CARD, EMOJI_FONT, F, INK, MUTED, RED, TopBar, boton, clickable, entrada,
                etiqueta_estado, fmt_fecha, limpiar, parse_fecha, tabla, titulo, vacio)


def estado_mesa(r):
    if r.ordenes_abiertas:
        return "Ocupada", "rojo"
    return "Libre", "verde"


class PanelMesero(ctk.CTkFrame):
    def __init__(self, app):
        super().__init__(app, fg_color="transparent")
        self.app, self.db, self.yo = app, app.db, app.yo
        self.mesa = None

        top = TopBar(self, app, f"Mesero · Zona {self.yo.zona}")
        top.pack(fill="x")
        boton(top.extra, "Pedir permiso", self.pedir_permiso, oscuro=False, height=36,
              corner_radius=18).pack()

        body = ctk.CTkFrame(self, fg_color="transparent")
        body.pack(fill="both", expand=True, padx=16, pady=16)
        side = ctk.CTkFrame(body, fg_color="transparent")
        side.pack(side="left", fill="y")
        titulo(side, "Mis mesas").pack(anchor="w", padx=4)
        self.left = ctk.CTkScrollableFrame(side, width=250, fg_color="transparent")
        self.left.pack(fill="y", expand=True)
        self.work = ctk.CTkFrame(body, fg_color="transparent")
        self.work.pack(side="left", fill="both", expand=True, padx=(16, 0))
        self.load_mesas()
        self.placeholder()

    # ---- mesas ----
    def load_mesas(self):
        limpiar(self.left)
        for r in self.db.call("pedidos.sp_mesas_mesero"):
            texto, tono = estado_mesa(r)
            sel = self.mesa is not None and self.mesa.id_mesa == r.id_mesa
            card = ctk.CTkFrame(self.left, fg_color=CARD, corner_radius=14,
                                border_width=2 if sel else 0, border_color=INK)
            card.pack(fill="x", pady=5, padx=2)
            card.grid_columnconfigure(0, weight=1)
            ctk.CTkLabel(card, text=f"Mesa {r.numero_mesa}", font=(F, 17, "bold"), text_color=INK,
                         anchor="w").grid(row=0, column=0, sticky="w", padx=14, pady=(10, 0))
            ctk.CTkLabel(card, text=f"Zona {r.zona} · 👥 {r.capacidad}", text_color=MUTED,
                         anchor="w").grid(row=1, column=0, sticky="w", padx=14, pady=(0, 10))
            etiqueta_estado(card, texto, tono).grid(row=0, column=1, rowspan=2, padx=12)
            clickable(card, lambda r=r: self.pick(r))

    def reset_work(self):
        limpiar(self.work)

    def placeholder(self):
        self.reset_work()
        vacio(self.work, "🧾", "Elige una mesa para empezar", "Verde = libre · Rojo = ocupada")

    def pick(self, r):
        self.mesa = r
        if r.ordenes_abiertas:
            self.show_order()
        else:
            self.show_open()
        self.load_mesas()

    # ---- abrir mesa ----
    def show_open(self):
        self.reset_work()
        card = ctk.CTkFrame(self.work, fg_color=CARD, corner_radius=18)
        card.place(relx=.5, rely=.45, anchor="center")
        ctk.CTkLabel(card, text="🪑", font=(EMOJI_FONT, 50)).pack(padx=60, pady=(28, 0))
        titulo(card, f"Mesa {self.mesa.numero_mesa} disponible").pack(padx=30)
        ctk.CTkLabel(card, text=f"Capacidad: {self.mesa.capacidad} personas", text_color=MUTED).pack(pady=(0, 14))

        # Si llega un cliente con reservación de hoy, el mesero la elige y la orden queda a su nombre
        self.reservas = self.db.call("reservaciones.sp_reservaciones_hoy")
        self.combo = None
        if self.reservas:
            opciones = ["Sin reservación"] + [f"{r.fecha_hora:%H:%M} · {r.cliente} · {r.num_personas} pers."
                                              for r in self.reservas]
            ctk.CTkLabel(card, text="¿Llegó un cliente con reservación?", text_color=MUTED).pack()
            self.combo = ctk.CTkComboBox(card, values=opciones, width=300, height=40, state="readonly",
                                         corner_radius=8, border_width=0, fg_color="#fff4d6",
                                         button_color="#fff4d6", command=self.elegir_reserva)
            self.combo.set(opciones[0])
            self.combo.pack(pady=(2, 12))

        self.ent = entrada(card, "Número de personas")
        self.ent.configure(justify="center")
        self.ent.pack()
        boton(card, "Abrir mesa", self.abrir, height=48, width=260, corner_radius=8,
              font=(F, 15, "bold")).pack(pady=(12, 28))

    def reserva_elegida(self):
        if self.combo is None or self.combo.get() == "Sin reservación":
            return None
        i = self.combo.cget("values").index(self.combo.get()) - 1
        return self.reservas[i]

    def elegir_reserva(self, _=None):
        r = self.reserva_elegida()
        self.ent.delete(0, "end")
        if r is not None:
            self.ent.insert(0, str(r.num_personas))

    def abrir(self):
        try:
            n = int(self.ent.get())
            assert n > 0
        except (ValueError, AssertionError):
            return messagebox.showwarning("Dato inválido", "Escribe un número de personas válido.")
        r = self.reserva_elegida()
        id_res = r.id_reservacion if r is not None else None
        try:
            self.db.call("pedidos.sp_abrir_mesa", self.mesa.id_mesa, n, id_res)
        except pyodbc.Error as e:
            return messagebox.showerror("No se pudo abrir la mesa", err_msg(e))
        self.refrescar_mesa_actual()
        self.show_order()

    def refrescar_mesa_actual(self):
        for r in self.db.call("pedidos.sp_mesas_mesero"):
            if r.id_mesa == self.mesa.id_mesa:
                self.mesa = r
        self.load_mesas()

    # ---- orden ----
    def show_order(self):
        try:
            orden = self.db.call("pedidos.sp_orden_de_mesa", self.mesa.id_mesa)[0]
        except (pyodbc.Error, IndexError) as e:
            messagebox.showerror("Error", err_msg(e) if isinstance(e, pyodbc.Error) else "La mesa ya no tiene orden.")
            return self.terminar()
        self.reset_work()
        sub = f"Cliente: {orden.cliente}" if orden.cliente else f"{orden.num_personas} personas"
        OrdenView(self.work, self.db, orden, self.mesa.numero_mesa, f"{self.yo.nombre} {self.yo.apellido}",
                  True, self.terminar, sub).pack(fill="both", expand=True)

    def terminar(self):
        self.mesa = None
        self.load_mesas()
        self.placeholder()

    # ---- permisos ----
    def pedir_permiso(self):
        PermisoDialog(self)


class PermisoDialog(ctk.CTkToplevel):
    def __init__(self, panel):
        super().__init__(panel)
        self.db = panel.db
        self.title("Pedir permiso")
        self.geometry("520x620")
        self.after(100, self.grab_set)
        titulo(self, "Pedir permiso", 22).pack(anchor="w", padx=30, pady=(22, 4))
        ctk.CTkLabel(self, text="El gerente lo aprueba o lo rechaza.", text_color=MUTED).pack(anchor="w", padx=30)
        self.fecha = entrada(self, "Fecha (DD/MM/AAAA)", width=440, valor=f"{date.today():%d/%m/%Y}")
        self.fecha.pack(padx=30, pady=(14, 6))
        self.motivo = entrada(self, "Motivo", width=440)
        self.motivo.pack(padx=30, pady=6)
        self.err = ctk.CTkLabel(self, text="", text_color=RED)
        self.err.pack()
        boton(self, "Enviar solicitud", self.enviar, height=46, corner_radius=8).pack(fill="x", padx=30)
        titulo(self, "Mis permisos", 18).pack(anchor="w", padx=30, pady=(18, 6))
        self.lista = ctk.CTkScrollableFrame(self, fg_color="transparent")
        self.lista.pack(fill="both", expand=True, padx=24, pady=(0, 16))
        self.cargar()

    def cargar(self):
        limpiar(self.lista)
        filas = [[fmt_fecha(p.fecha), p.motivo or "", (p.estado_permiso or "").capitalize()]
                 for p in self.db.call("personal.sp_mis_permisos")]
        tabla(self.lista, [("Fecha", 90, "w"), ("Motivo", 200, "w"), ("Estado", 90, "w")], filas).pack(fill="x")

    def enviar(self):
        f = parse_fecha(self.fecha.get())
        if not f:
            return self.err.configure(text="Escribe la fecha como DD/MM/AAAA")
        try:
            self.db.call("personal.sp_solicitar_permiso", f, self.motivo.get().strip())
        except pyodbc.Error as e:
            return self.err.configure(text=err_msg(e))
        self.err.configure(text="")
        self.motivo.delete(0, "end")
        self.cargar()
