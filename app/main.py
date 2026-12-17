"""
Restaurante Las Camelias - Interfaz (mismo diseño de la interfaz original del mesero)

Requisitos:  pip install -r requirements.txt   (customtkinter, pyodbc)
Antes de usarla ejecuta en SQL Server los scripts de la carpeta sql/ en orden (01 a 05).
Inicia sesión con un usuario de SQL Server (ver README): admin, gerente, leo, ana, ...

Ejecutar desde la raíz del repo:   python app/main.py
"""
import customtkinter as ctk
import pyodbc

from db import BASE, SERVIDOR, Db, err_msg, mensaje_conexion
from panel_admin import PanelAdmin
from panel_cliente import PanelCliente
from panel_gerente import PanelGerente
from panel_mesero import PanelMesero
from ui import APP_NAME, BG, CHIP, F, INK, MUTED, RED, boton, logo

PANELES = {"admin": PanelAdmin, "gerente": PanelGerente, "mesero": PanelMesero, "cliente": PanelCliente}


# ------------------------- LOGIN -------------------------
class LoginFrame(ctk.CTkFrame):
    def __init__(self, app):
        super().__init__(app, fg_color="transparent")
        self.app = app
        left = ctk.CTkFrame(self, fg_color=INK, corner_radius=0, width=520)
        left.pack(side="left", fill="y")
        left.pack_propagate(False)
        brand = ctk.CTkFrame(left, fg_color="transparent")
        brand.place(relx=.5, rely=.5, anchor="center")
        logo(brand, "white", 38).pack()
        ctk.CTkLabel(brand, text="Reservaciones, pedidos y cuentas en un solo lugar", text_color="#a3a3a3",
                     font=(F, 15)).pack(pady=(8, 0))

        form = ctk.CTkFrame(self, fg_color="transparent")
        form.place(relx=.5, rely=.5, anchor="center", x=260)
        ctk.CTkLabel(form, text="Bienvenido", font=(F, 32, "bold"), text_color=INK).pack(anchor="w")
        ctk.CTkLabel(form, text="Inicia sesión con tu usuario del restaurante", text_color=MUTED).pack(anchor="w", pady=(0, 22))
        self.user = ctk.CTkEntry(form, placeholder_text="Usuario", width=340, height=50,
                                 corner_radius=8, fg_color=CHIP, border_width=0)
        self.user.pack(pady=5)
        self.pw = ctk.CTkEntry(form, placeholder_text="Contraseña", show="•", width=340, height=50,
                               corner_radius=8, fg_color=CHIP, border_width=0)
        self.pw.pack(pady=5)
        self.err = ctk.CTkLabel(form, text="", text_color=RED, wraplength=340, justify="left")
        self.err.pack(pady=4)
        self.btn = boton(form, "Continuar", self.login, height=50, width=340, corner_radius=8, font=(F, 15, "bold"))
        self.btn.pack()
        ctk.CTkLabel(form, text=f"Servidor: {SERVIDOR} · Base: {BASE}", text_color=MUTED,
                     font=(F, 11)).pack(pady=(14, 0))
        self.pw.bind("<Return>", lambda e: self.login())
        self.user.bind("<Return>", lambda e: self.pw.focus())
        self.user.focus()

    def login(self):
        usuario, clave = self.user.get().strip(), self.pw.get()
        if not usuario or not clave:
            return self.err.configure(text="Escribe tu usuario y contraseña.")
        self.err.configure(text="Conectando…", text_color=MUTED)
        self.update()
        # 1. SQL Server valida el LOGIN (usuario y contraseña)
        try:
            db = Db(usuario, clave)
        except pyodbc.Error as e:
            return self.err.configure(text=mensaje_conexion(e), text_color=RED)
        # 2. La base dice qué rol tiene y quién es
        try:
            r = db.call("seguridad.sp_mi_usuario")
        except pyodbc.Error as e:
            db.cerrar()
            return self.err.configure(text=err_msg(e), text_color=RED)
        if not r:
            db.cerrar()
            return self.err.configure(text="Tu usuario no está dado de alta en el restaurante o está desactivado.",
                                      text_color=RED)
        self.app.entrar(db, r[0])


# ------------------------- APP -------------------------
class App(ctk.CTk):
    def __init__(self):
        super().__init__(fg_color=BG)
        self.title(APP_NAME)
        self.geometry("1360x800")
        self.minsize(1200, 700)
        self.db = self.yo = None
        self.show_login()

    def clear(self):
        for w in self.winfo_children():
            w.destroy()

    def show_login(self):
        self.clear()
        LoginFrame(self).pack(fill="both", expand=True)

    def entrar(self, db, yo):
        self.db, self.yo = db, yo
        self.title(f"{APP_NAME} · {yo.rol.capitalize()}")
        self.clear()
        PANELES[yo.rol](self).pack(fill="both", expand=True)

    def salir(self):
        if self.db is not None:
            self.db.cerrar()
        self.db = self.yo = None
        self.title(APP_NAME)
        self.show_login()


if __name__ == "__main__":
    App().mainloop()
