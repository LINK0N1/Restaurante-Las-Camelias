"""Conexión a SQL Server.

Cada persona entra con SU login de SQL Server (el que creó el administrador),
así SQL Server decide qué puede hacer cada quien con los GRANT de sql/05_usuarios.sql.
La IP del servidor y el nombre de la base se leen de config.ini (en la raíz del repo).
"""
import configparser
import re
from pathlib import Path

import pyodbc

RAIZ = Path(__file__).resolve().parent.parent


def _leer_config():
    cfg = configparser.ConfigParser()
    # config.ejemplo.ini trae los valores por defecto; config.ini (si existe) los reemplaza
    cfg.read([RAIZ / "config.ejemplo.ini", RAIZ / "config.ini"], encoding="utf-8")
    sec = cfg["servidor"] if cfg.has_section("servidor") else {}
    return sec.get("servidor", "localhost"), sec.get("base", "RestauranteLasCamelias")


SERVIDOR, BASE = _leer_config()


def _detectar_driver():
    """Usa el driver ODBC de SQL Server más nuevo que esté instalado (18, 17, ...)."""
    drivers = sorted(d for d in pyodbc.drivers() if d.startswith("ODBC Driver") and "SQL Server" in d)
    return drivers[-1] if drivers else "ODBC Driver 17 for SQL Server"


def err_msg(e):
    """Deja solo el texto del RAISERROR (sin '[Microsoft][ODBC Driver...]' ni códigos)."""
    texto = str(e.args[-1]) if e.args else str(e)
    texto = texto.split("[SQL Server]")[-1]
    texto = re.sub(r"\s*\(\d+\)\s*\(SQL\w+\)\s*$", "", texto)
    return texto.strip()


def mensaje_conexion(e):
    """Traduce los errores típicos al iniciar sesión a algo que se entienda."""
    t = str(e)
    if "18470" in t:
        return "Tu usuario está deshabilitado. Pídele al administrador que lo habilite."
    if "18456" in t:
        return "Usuario o contraseña incorrectos."
    if "4060" in t:
        return f"Tu usuario no tiene acceso a la base {BASE}."
    if "IM002" in t:
        return "Falta instalar el ODBC Driver 17 o 18 for SQL Server."
    if "233" in t or "canalización" in t or "pipe" in t.lower():
        return ("El servidor rechazó la conexión. Revisa que SQL Server esté en modo mixto "
                "(SQL Server and Windows Authentication) y reinicia el servicio.")
    return f"No se pudo conectar a {SERVIDOR}. Revisa que SQL Server esté encendido y la IP en config.ini."


class Db:
    """Una conexión abierta con el usuario y contraseña que se escribieron en el login."""

    def __init__(self, usuario, clave, base=BASE):
        self.usuario, self._clave, self.base = usuario, clave, base
        self.cn = None
        self.conectar()

    def _cadena(self, base):
        clave = self._clave.replace("}", "}}")          # por si la contraseña trae llaves o ;
        return (f"DRIVER={{{_detectar_driver()}}};SERVER={SERVIDOR};DATABASE={base};"
                f"UID={self.usuario};PWD={{{clave}}};TrustServerCertificate=yes;")

    def conectar(self):
        self.cn = pyodbc.connect(self._cadena(self.base), autocommit=True, timeout=8)

    def cerrar(self):
        if self.cn is not None:
            try:
                self.cn.close()
            except pyodbc.Error:
                pass
            self.cn = None

    def otra_base(self, base):
        """Otra conexión con el mismo usuario a otra base (el admin la usa con master)."""
        return Db(self.usuario, self._clave, base)

    def call(self, sp, *params):
        """Ejecuta un procedimiento almacenado y devuelve sus filas (si las hay)."""
        cur = self.cn.cursor()
        cur.execute(f"EXEC {sp} " + ",".join("?" * len(params)), params)
        filas = cur.fetchall() if cur.description else []
        # Se leen los resultados que sigan para que el procedimiento termine completo
        # (por ejemplo sp_recibos_nuevos: primero regresa los recibos y después los marca como vistos)
        while cur.nextset():
            pass
        return filas

    def query(self, sql, *params):
        """SELECT normal (vistas y tablas que el usuario tiene permiso de leer)."""
        cur = self.cn.cursor()
        cur.execute(sql, params) if params else cur.execute(sql)
        return cur.fetchall()

    def run(self, sql, *params):
        """Instrucciones sin resultado (CREATE LOGIN, GRANT, BACKUP, RESTORE...).
        Recorre todos los mensajes para esperar a que SQL Server termine."""
        cur = self.cn.cursor()
        cur.execute(sql, params) if params else cur.execute(sql)
        while cur.nextset():
            pass
