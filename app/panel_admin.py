"""Panel del administrador (sysadmin): crear usuarios (LOGIN + USER + GRANT, igual que el ejemplo
de la maestra), habilitarlos o deshabilitarlos, cambiar contraseñas, respaldar y restaurar la base."""
import re
from datetime import datetime
from tkinter import messagebox

import customtkinter as ctk
import pyodbc

from db import BASE, err_msg
from permisos import PERMISOS
from ui import (CARD, CHIP, F, MUTED, RED, Chips, FormDialog, TopBar, boton, entrada,
                fmt_fecha, limpiar, stat, tabla, titulo)

SECCIONES = ["Usuarios", "Respaldos", "Bitácora"]
ROLES = ["mesero", "cliente", "gerente", "admin"]
LOGIN_OK = re.compile(r"[a-z][a-z0-9_]{2,29}")
ARCHIVO_OK = re.compile(r"[\w\-. :\\/]+\.bak", re.IGNORECASE)


def comillas(texto):
    """Para meter un texto dentro de '...' en SQL: una comilla se escribe dos veces."""
    return texto.replace("'", "''")


class PanelAdmin(ctk.CTkFrame):
    def __init__(self, app):
        super().__init__(app, fg_color="transparent")
        self.app, self.db, self.yo = app, app.db, app.yo
        TopBar(self, app, f"Administrador · {self.db.usuario}").pack(fill="x")
        nav = ctk.CTkFrame(self, fg_color="transparent")
        nav.pack(fill="x", padx=20, pady=(14, 0))
        self.chips = Chips(nav, SECCIONES, self.ir)
        self.chips.pack(side="left")
        self.work = ctk.CTkFrame(self, fg_color="transparent")
        self.work.pack(fill="both", expand=True, padx=20, pady=14)
        self.ir("Usuarios")

    def ir(self, seccion):
        self.seccion = seccion
        self.chips.select(seccion, notify=False)
        limpiar(self.work)
        s = ctk.CTkScrollableFrame(self.work, fg_color="transparent")
        s.pack(fill="both", expand=True)
        {"Usuarios": self.usuarios, "Respaldos": self.respaldos, "Bitácora": self.bitacora}[seccion](s)

    def bitacora_add(self, accion, detalle):
        self.db.run("INSERT INTO seguridad.bitacora_admin (accion, detalle, ejecutado_por) VALUES (?, ?, ?)",
                    accion, detalle[:500], self.db.usuario)

    # ------------------------- USUARIOS -------------------------
    def lista_usuarios(self):
        """Cada persona guarda su login en login_sql; el rol depende de la tabla donde está.
        Si el login está habilitado lo dice SQL Server (sys.server_principals)."""
        estado = ("(SELECT SP.is_disabled FROM sys.server_principals AS SP "
                  "WHERE SP.name = T.login_sql COLLATE DATABASE_DEFAULT) AS deshabilitado")
        us = []
        for rol, tabla_sql in (("gerente", "personal.gerente"), ("mesero", "personal.mesero"),
                               ("cliente", "reservaciones.cliente")):
            for r in self.db.query(f"SELECT T.login_sql, T.nombre + ' ' + T.apellido AS persona, {estado} "
                                   f"FROM {tabla_sql} AS T WHERE T.login_sql IS NOT NULL ORDER BY T.login_sql"):
                us.append((r.login_sql, rol, r.persona, r.deshabilitado))
        return us

    def usuarios(self, s):
        head = ctk.CTkFrame(s, fg_color="transparent")
        head.pack(fill="x")
        titulo(head, "Usuarios").pack(side="left")
        boton(head, "+ Nuevo usuario", lambda: NuevoUsuario(self)).pack(side="right")
        ctk.CTkLabel(s, text="Cada usuario es un LOGIN de SQL Server con su USER en la base y los permisos de su rol. "
                             "Los administradores (sysadmin) no aparecen aquí.", text_color=MUTED,
                     wraplength=900, justify="left").pack(anchor="w", pady=(0, 10))
        us = self.lista_usuarios()
        filas = [[u[0], u[1].capitalize(), u[2], "Sin login en SQL Server" if u[3] is None else
                  ("Deshabilitado" if u[3] else "Habilitado")] for u in us]

        def acciones(i):
            login, _, _, desh = us[i]
            if desh is None:
                return []
            return [("Habilitar" if desh else "Deshabilitar", lambda: self.habilitar(login, desh), bool(desh)),
                    ("Contraseña", lambda: self.cambiar_clave(login), False)]
        tabla(s, [("Usuario", 120, "w"), ("Rol", 80, "w"), ("Persona", 220, "w"), ("Estado", 150, "w")],
              filas, acciones, resaltar=lambda i: "rojo" if us[i][3] else None).pack(fill="x")

    def habilitar(self, login, deshabilitado):
        accion = "ENABLE" if deshabilitado else "DISABLE"
        texto = "habilitar" if deshabilitado else "deshabilitar"
        if not messagebox.askyesno("Usuario", f"¿Seguro que quieres {texto} a «{login}»?"):
            return
        try:
            self.db.run(f"ALTER LOGIN [{login}] {accion}")
            self.bitacora_add("HABILITAR" if deshabilitado else "DESHABILITAR", login)
        except pyodbc.Error as e:
            messagebox.showerror("Error", err_msg(e))
        self.ir("Usuarios")

    def cambiar_clave(self, login):
        def ok(d):
            if len(d["clave"]) < 8:
                return "La contraseña debe tener al menos 8 caracteres."
            if d["clave"] != d["clave2"]:
                return "Las contraseñas no coinciden."
            try:
                self.db.run(f"ALTER LOGIN [{login}] WITH PASSWORD = '{comillas(d['clave'])}'")
                self.bitacora_add("CONTRASEÑA", login)
            except pyodbc.Error as e:
                return err_msg(e)
            messagebox.showinfo("Listo", f"Se cambió la contraseña de «{login}».")
            return None
        FormDialog(self, f"Contraseña de {login}", [
            dict(k="clave", label="Nueva contraseña", tipo="clave"),
            dict(k="clave2", label="Repítela", tipo="clave")], ok)

    def crear_usuario(self, login, clave, rol, id_persona, cliente):
        """Mismos pasos que el documento de la maestra: CREATE LOGIN -> CREATE USER -> GRANT.
        Después se guarda el login en la persona (login_sql). Regresa un texto de error o None."""
        if login in [u[0] for u in self.lista_usuarios()]:
            return f"El usuario «{login}» ya lo tiene otra persona."
        hecho = []
        try:
            # 1. LOGIN a nivel servidor
            self.db.run(f"CREATE LOGIN [{login}] WITH PASSWORD = '{comillas(clave)}', "
                        f"DEFAULT_DATABASE = [{BASE}], CHECK_POLICY = ON, CHECK_EXPIRATION = OFF")
            hecho.append("login")
            if rol == "admin":
                self.db.run(f"ALTER SERVER ROLE sysadmin ADD MEMBER [{login}]")
            else:
                # 2. USER dentro de la base   3. GRANT según el rol
                self.db.run(f"CREATE USER [{login}] FOR LOGIN [{login}]")
                hecho.append("user")
                for g in PERMISOS[rol]:
                    self.db.run(g.format(u=f"[{login}]"))
            # 4. Ligar el login con su persona
            if rol == "mesero":
                self.db.run("UPDATE personal.mesero SET login_sql = ? WHERE id_mesero = ?", login, id_persona)
            elif rol == "gerente":
                self.db.run("UPDATE personal.gerente SET login_sql = ? WHERE id_gerente = ?", login, id_persona)
            elif rol == "cliente":
                self.db.run("INSERT INTO reservaciones.cliente (nombre, apellido, telefono, email, login_sql) "
                            "VALUES (?, ?, ?, ?, ?)", *cliente, login)
            self.bitacora_add("CREAR_USUARIO", f"{login} ({rol})")
            return None
        except pyodbc.Error as e:
            # Si algo falló a la mitad, se deshace lo que sí se alcanzó a crear
            for paso in reversed(hecho):
                try:
                    self.db.run(f"DROP USER [{login}]" if paso == "user" else f"DROP LOGIN [{login}]")
                except pyodbc.Error:
                    pass
            return err_msg(e)

    # ------------------------- RESPALDOS -------------------------
    def respaldos(self, s):
        titulo(s, "Respaldos").pack(anchor="w")
        ctk.CTkLabel(s, text=f"Respalda y restaura la base {BASE}. Los archivos .bak se guardan en la carpeta de "
                             "respaldos de SQL Server (Backup) si no escribes otra ruta.",
                     text_color=MUTED, wraplength=900, justify="left").pack(anchor="w", pady=(0, 12))
        k = ctk.CTkFrame(s, fg_color="transparent")
        k.pack(fill="x")
        ult = self.db.query("SELECT TOP 1 fecha, detalle FROM seguridad.bitacora_admin "
                            "WHERE accion = 'RESPALDO' ORDER BY fecha DESC")
        stat(k, "Último respaldo", fmt_fecha(ult[0].fecha) if ult else "Ninguno", destacado=True).pack(side="left", padx=(0, 8))
        acciones = ctk.CTkFrame(s, fg_color=CARD, corner_radius=14)
        acciones.pack(fill="x", pady=14)
        boton(acciones, "Respaldar ahora", self.respaldar, height=44).pack(side="left", padx=16, pady=14)
        self.archivo = entrada(acciones, "Archivo .bak para restaurar (ej. RestauranteLasCamelias_20261207.bak)", width=460)
        self.archivo.pack(side="left", padx=8)
        boton(acciones, "Restaurar", lambda: self.restaurar(self.archivo.get().strip()), oscuro=False,
              height=44).pack(side="left", padx=8)
        self.estado = ctk.CTkLabel(s, text="", text_color=MUTED)
        self.estado.pack(anchor="w")

        titulo(s, "Respaldos hechos desde la app", 18).pack(anchor="w", pady=(16, 6))
        hechos = self.db.query("SELECT fecha, detalle, ejecutado_por FROM seguridad.bitacora_admin "
                               "WHERE accion = 'RESPALDO' ORDER BY fecha DESC")
        tabla(s, [("Fecha", 140, "w"), ("Archivo", 360, "w"), ("Hizo", 100, "w")],
              [[fmt_fecha(h.fecha), h.detalle, h.ejecutado_por] for h in hechos],
              lambda i: [("Restaurar", lambda h=hechos[i]: self.restaurar(h.detalle), False)]).pack(fill="x")

    def avisar(self, texto):
        self.estado.configure(text=texto)
        self.update()

    def respaldar(self):
        archivo = f"{BASE}_{datetime.now():%Y%m%d_%H%M%S}.bak"
        self.avisar("Respaldando…")
        try:
            master = self.db.otra_base("master")
            master.run(f"BACKUP DATABASE [{BASE}] TO DISK = '{comillas(archivo)}' WITH INIT")
            master.cerrar()
            self.bitacora_add("RESPALDO", archivo)
        except pyodbc.Error as e:
            self.avisar("")
            return messagebox.showerror("No se pudo respaldar", err_msg(e))
        messagebox.showinfo("Respaldo listo", f"Se guardó {archivo}")
        self.ir("Respaldos")

    def restaurar(self, archivo):
        if not ARCHIVO_OK.fullmatch(archivo or ""):
            return messagebox.showwarning("Archivo", "Escribe el nombre del archivo .bak a restaurar.")
        if not messagebox.askyesno("Restaurar base",
                                   f"Se va a reemplazar TODA la base {BASE} con el respaldo:\n{archivo}\n\n"
                                   "Todo lo que se haya hecho después de ese respaldo se pierde y se "
                                   "desconecta a quien esté usando el sistema. ¿Continuar?"):
            return
        self.avisar("Restaurando… no cierres la ventana")
        self.db.cerrar()                     # no se puede restaurar estando conectado a la base
        error = None
        try:
            master = self.db.otra_base("master")
            try:
                master.run(f"ALTER DATABASE [{BASE}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE")
                master.run(f"RESTORE DATABASE [{BASE}] FROM DISK = '{comillas(archivo)}' WITH REPLACE")
            finally:
                master.run(f"ALTER DATABASE [{BASE}] SET MULTI_USER")
                master.cerrar()
        except pyodbc.Error as e:
            error = err_msg(e)
        self.db.conectar()
        if error:
            self.avisar("")
            return messagebox.showerror("No se pudo restaurar", error)
        self.bitacora_add("RESTAURACION", archivo)
        messagebox.showinfo("Restauración lista", f"La base quedó como en el respaldo {archivo}")
        self.ir("Respaldos")

    # ------------------------- BITÁCORA -------------------------
    def bitacora(self, s):
        titulo(s, "Bitácora del administrador").pack(anchor="w", pady=(0, 10))
        b = self.db.query("SELECT TOP 200 fecha, accion, detalle, ejecutado_por FROM seguridad.bitacora_admin "
                          "ORDER BY fecha DESC")
        tabla(s, [("Fecha", 140, "w"), ("Acción", 130, "w"), ("Detalle", 380, "w"), ("Hizo", 100, "w")],
              [[fmt_fecha(x.fecha), x.accion, x.detalle, x.ejecutado_por] for x in b]).pack(fill="x")


class NuevoUsuario(ctk.CTkToplevel):
    """Formulario que cambia según el rol: mesero/gerente se ligan a una persona que ya existe;
    un cliente nuevo se da de alta aquí mismo."""
    def __init__(self, panel):
        super().__init__(panel)
        self.panel, self.db = panel, panel.db
        self.title("Nuevo usuario")
        self.geometry("460x720")
        self.after(100, self.grab_set)
        titulo(self, "Nuevo usuario", 22).pack(anchor="w", padx=30, pady=(22, 2))
        ctk.CTkLabel(self, text="Se crea el LOGIN, su USER en la base y sus permisos.",
                     text_color=MUTED).pack(anchor="w", padx=30, pady=(0, 10))
        self.login = entrada(self, "Usuario (minúsculas, sin espacios)", width=400)
        self.login.pack(padx=30, pady=4)
        self.clave = entrada(self, "Contraseña (mín. 8, con mayúscula, número y símbolo)", width=400, show="•")
        self.clave.pack(padx=30, pady=4)
        ctk.CTkLabel(self, text="Rol", text_color=MUTED).pack(anchor="w", padx=30, pady=(8, 0))
        self.rol = "mesero"
        Chips(self, ROLES, self.set_rol, value="mesero").pack(anchor="w", padx=27, pady=4)
        self.extra = ctk.CTkFrame(self, fg_color="transparent")
        self.extra.pack(fill="x", padx=30, pady=6)
        self.err = ctk.CTkLabel(self, text="", text_color=RED, wraplength=400)
        self.err.pack(pady=4)
        boton(self, "Crear usuario", self.crear, height=46, corner_radius=8).pack(fill="x", padx=30, pady=(0, 18))
        self.set_rol("mesero")

    def set_rol(self, rol):
        self.rol = rol
        limpiar(self.extra)
        self.combo = None
        self.cli = {}
        if rol == "mesero":
            self.personas = self.db.query(
                "SELECT id_mesero AS id, nombre + ' ' + apellido AS nombre FROM personal.mesero "
                "WHERE activo = 1 AND login_sql IS NULL ORDER BY nombre")
        elif rol == "gerente":
            self.personas = self.db.query(
                "SELECT id_gerente AS id, nombre + ' ' + apellido AS nombre FROM personal.gerente "
                "WHERE login_sql IS NULL ORDER BY nombre")
        if rol in ("mesero", "gerente"):
            ctk.CTkLabel(self.extra, text=f"¿Qué {rol} va a usar este usuario?", text_color=MUTED).pack(anchor="w")
            nombres = [p.nombre for p in self.personas] or [f"(todos los {rol}s ya tienen usuario)"]
            self.combo = ctk.CTkComboBox(self.extra, values=nombres, height=40, state="readonly", corner_radius=8,
                                         border_width=0, fg_color=CHIP, button_color=CHIP)
            self.combo.set(nombres[0])
            self.combo.pack(fill="x", pady=4)
            if rol == "mesero":
                ctk.CTkLabel(self.extra, text="Si el mesero no aparece, primero el gerente lo da de alta.",
                             text_color=MUTED, font=(F, 12)).pack(anchor="w")
        elif rol == "cliente":
            ctk.CTkLabel(self.extra, text="Datos del cliente", text_color=MUTED).pack(anchor="w")
            for k, ph in [("nombre", "Nombre"), ("apellido", "Apellido"), ("email", "Correo"),
                          ("telefono", "Teléfono")]:
                e = entrada(self.extra, ph, width=400)
                e.pack(pady=3)
                self.cli[k] = e
        else:
            ctk.CTkLabel(self.extra, text="Tendrá control total del servidor (rol sysadmin).",
                         text_color=RED).pack(anchor="w")

    def crear(self):
        login, clave = self.login.get().strip().lower(), self.clave.get()
        if not LOGIN_OK.fullmatch(login):
            return self.err.configure(text="El usuario debe empezar con letra y llevar solo letras minúsculas, "
                                           "números o _ (3 a 30).")
        if len(clave) < 8:
            return self.err.configure(text="La contraseña debe tener al menos 8 caracteres.")
        id_persona = cliente = None
        if self.rol in ("mesero", "gerente"):
            if not self.personas:
                return self.err.configure(text=f"No hay {self.rol}s sin usuario.")
            id_persona = self.personas[[p.nombre for p in self.personas].index(self.combo.get())].id
        elif self.rol == "cliente":
            v = {k: e.get().strip() for k, e in self.cli.items()}
            if not v["nombre"] or not v["apellido"] or not v["email"]:
                return self.err.configure(text="Nombre, apellido y correo son obligatorios.")
            cliente = (v["nombre"], v["apellido"], v["telefono"] or None, v["email"])
        error = self.panel.crear_usuario(login, clave, self.rol, id_persona, cliente)
        if error:
            return self.err.configure(text=error)
        messagebox.showinfo("Usuario creado", f"«{login}» ya puede iniciar sesión.")
        self.destroy()
        self.panel.ir("Usuarios")
