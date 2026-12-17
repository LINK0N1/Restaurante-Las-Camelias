"""Diseño compartido por todos los paneles (mismo estilo de la interfaz del mesero original):
paleta, logo, botones tipo pastilla, tablas, formularios, recibo y diálogo de pago."""
import re
import textwrap
from datetime import date, datetime
from tkinter import filedialog, messagebox

import customtkinter as ctk

APP_NAME = "Restaurante Las Camelias"

# Paleta (la misma de la interfaz original)
BG, CARD, INK, GREEN, RED = "#f6f6f6", "#ffffff", "#000000", "#06c167", "#e11900"
MUTED, CHIP, AMBER = "#6b6b6b", "#eeeeee", "#a16207"
EMOJI_FONT = "Segoe UI Emoji"
F = "Segoe UI"

PROPINAS = {"0%": 0, "5%": 5, "10%": 10, "15%": 15, "20%": 20}
DESCUENTOS = {"0%": 0, "5%": 5, "10%": 10}          # máximo 10%, opcional del mesero
FORMA_PAGO = {"Efectivo": 1, "Tarjeta": 2}
USOS_CFDI = ["G03 Gastos en general", "G01 Adquisición de mercancías", "S01 Sin efectos fiscales"]

ctk.set_appearance_mode("light")
ctk.set_default_color_theme("blue")

EMOJIS = [("pizza", "🍕"), ("taco", "🌮"), ("volcan", "🌮"), ("nacho", "🧀"), ("tequeño", "🧀"),
          ("alita", "🍗"), ("ensalada", "🥗"), ("spaghetti", "🍝"), ("lasagna", "🍝"), ("chow", "🍜"),
          ("arroz", "🍚"), ("milanesa", "🥩"), ("pollo", "🍗"), ("pechuga", "🍗"), ("refresco", "🥤"),
          ("agua", "🧃"), ("limonada", "🍋"), ("cerveza", "🍺"), ("caf", "☕"), ("espresso", "☕"),
          ("capuchino", "☕"), ("bacalao", "🐟"), ("romerito", "🌿"), ("ponche", "🍹")]


# ------------------------- utilidades -------------------------
def emoji(nombre):
    n = nombre.lower()
    return next((e for k, e in EMOJIS if k in n), "🍽️")


def money(x):
    return f"${float(x or 0):,.2f}"


def fmt_fecha(x, hora=True):
    if x is None:
        return ""
    if isinstance(x, datetime):
        return f"{x:%d/%m/%Y %H:%M}" if hora else f"{x:%d/%m/%Y}"
    if isinstance(x, date):
        return f"{x:%d/%m/%Y}"
    return str(x)


def parse_fecha(texto):
    """'07/12/2026' -> date. Regresa None si no es válida."""
    try:
        return datetime.strptime(texto.strip(), "%d/%m/%Y").date()
    except ValueError:
        return None


def clickable(w, fn):
    w.bind("<Button-1>", lambda e: fn())
    for c in w.winfo_children():
        clickable(c, fn)


def limpiar(frame):
    for w in frame.winfo_children():
        w.destroy()


def logo(parent, color, size):
    f = ctk.CTkFrame(parent, fg_color="transparent")
    ctk.CTkLabel(f, text="Restaurante ", font=(F, size), text_color=color).pack(side="left")
    ctk.CTkLabel(f, text="Las Camelias", font=(F, size, "bold"), text_color=GREEN).pack(side="left")
    return f


def boton(parent, texto, fn, oscuro=True, **kw):
    """Botón negro (acción principal) o gris (secundaria), como en la interfaz original."""
    kw.setdefault("height", 40)
    kw.setdefault("corner_radius", 20)
    kw.setdefault("font", (F, 13, "bold"))
    if oscuro:
        return ctk.CTkButton(parent, text=texto, command=fn, fg_color=INK, hover_color="#333333", **kw)
    return ctk.CTkButton(parent, text=texto, command=fn, fg_color=CHIP, text_color=INK,
                         hover_color="#dddddd", **kw)


def entrada(parent, ph, width=260, show=None, valor=None):
    e = ctk.CTkEntry(parent, placeholder_text=ph, height=42, width=width, show=show,
                     corner_radius=8, fg_color=CHIP, border_width=0)
    if valor not in (None, ""):
        e.insert(0, str(valor))
    return e


def titulo(parent, texto, size=24):
    return ctk.CTkLabel(parent, text=texto, font=(F, size, "bold"), text_color=INK)


def etiqueta_estado(parent, texto, tono):
    """Pastilla de color: tono = 'verde' | 'rojo' | 'ambar' | 'gris'."""
    colores = {"verde": ("#d9f7e8", "#047857"), "rojo": ("#fde2de", RED),
               "ambar": ("#fff4d6", AMBER), "gris": (CHIP, MUTED)}
    bg, fg = colores[tono]
    return ctk.CTkLabel(parent, text=texto, height=26, corner_radius=13, fg_color=bg, text_color=fg,
                        font=(F, 12, "bold"), width=max(74, 8 * len(texto) + 20))


def vacio(parent, icono, texto, sub=""):
    box = ctk.CTkFrame(parent, fg_color="transparent")
    box.place(relx=.5, rely=.45, anchor="center")
    ctk.CTkLabel(box, text=icono, font=(EMOJI_FONT, 54)).pack()
    ctk.CTkLabel(box, text=texto, font=(F, 20, "bold"), text_color=INK).pack()
    if sub:
        ctk.CTkLabel(box, text=sub, text_color=MUTED).pack()
    return box


def stat(parent, etiqueta, valor, destacado=False):
    """Tarjeta con un número grande (para reportes y corte de caja)."""
    c = ctk.CTkFrame(parent, fg_color=INK if destacado else CARD, corner_radius=14)
    ctk.CTkLabel(c, text=etiqueta, text_color="#a3a3a3" if destacado else MUTED,
                 font=(F, 13)).pack(anchor="w", padx=16, pady=(12, 0))
    ctk.CTkLabel(c, text=valor, text_color="white" if destacado else INK,
                 font=(F, 26, "bold")).pack(anchor="w", padx=16, pady=(0, 12))
    return c


class Chips(ctk.CTkFrame):
    """Botones tipo 'pastilla' (una sola opción activa), como las categorías de Uber Eats."""
    def __init__(self, master, values, command, value=None):
        super().__init__(master, fg_color="transparent")
        self.command, self.btns, self.value = command, {}, None
        for v in values:
            b = ctk.CTkButton(self, text=v, height=34, corner_radius=17, width=max(48, 9 * len(v) + 26),
                              font=(F, 13, "bold"), command=lambda v=v: self.select(v))
            b.pack(side="left", padx=3)
            self.btns[v] = b
        self.select(value if value in values else values[0], notify=False)

    def select(self, v, notify=True):
        self.value = v
        for k, b in self.btns.items():
            on = k == v
            b.configure(fg_color=INK if on else CHIP, text_color="white" if on else INK,
                        hover_color="#333333" if on else "#dddddd")
        if notify:
            self.command(v)


class TopBar(ctk.CTkFrame):
    """Barra superior: logo, (espacio para botones), nombre del usuario, avatar y Salir."""
    def __init__(self, parent, app, rol_texto):
        super().__init__(parent, height=66, corner_radius=0, fg_color=CARD)
        yo = app.yo
        logo(self, INK, 22).pack(side="left", padx=24, pady=14)
        boton(self, "Salir", app.salir, oscuro=False, width=70, height=36,
              corner_radius=18).pack(side="right", padx=20)
        ctk.CTkLabel(self, text=f"{yo.nombre} {yo.apellido}\n{rol_texto}", justify="right",
                     text_color=INK, font=(F, 12, "bold")).pack(side="right", padx=8)
        ctk.CTkLabel(self, text=yo.nombre[0].upper(), width=40, height=40, corner_radius=20, fg_color=INK,
                     text_color="white", font=(F, 16, "bold")).pack(side="right")
        self.extra = ctk.CTkFrame(self, fg_color="transparent")     # botones propios de cada panel
        self.extra.pack(side="right", padx=16)


def tabla(parent, columnas, filas, acciones=None, resaltar=None):
    """Tabla sencilla en tarjetas.
    columnas: [(titulo, ancho, 'w'|'e'), ...]
    filas: lista de listas de textos
    acciones(i): lista de (texto, funcion, oscuro) para la fila i
    resaltar(i): None | 'verde' | 'rojo' para marcar una fila"""
    box = ctk.CTkFrame(parent, fg_color="transparent")
    head = ctk.CTkFrame(box, fg_color="transparent")
    head.pack(fill="x", padx=4)
    for j, (t, w, a) in enumerate(columnas):
        ctk.CTkLabel(head, text=t, width=w, anchor=a, text_color=MUTED,
                     font=(F, 12, "bold")).grid(row=0, column=j, padx=8, pady=(0, 4))
    if not filas:
        ctk.CTkLabel(box, text="Sin registros", text_color=MUTED).pack(pady=20)
    for i, fila in enumerate(filas):
        tono = resaltar(i) if resaltar else None
        borde = {"verde": GREEN, "rojo": RED}.get(tono)
        row = ctk.CTkFrame(box, fg_color=CARD, corner_radius=12, border_width=2 if borde else 0,
                           border_color=borde or CARD)
        row.pack(fill="x", pady=3)
        for j, (t, w, a) in enumerate(columnas):
            ctk.CTkLabel(row, text=str(fila[j]), width=w, anchor=a, text_color=INK, wraplength=w,
                         justify="left" if a == "w" else "right",
                         font=(F, 13)).grid(row=0, column=j, padx=8, pady=9)
        if acciones:
            acc = ctk.CTkFrame(row, fg_color="transparent")
            acc.grid(row=0, column=len(columnas), padx=8)
            for texto, fn, oscuro in acciones(i):
                boton(acc, texto, fn, oscuro=oscuro, height=30, corner_radius=15,
                      width=max(70, 8 * len(texto) + 24), font=(F, 12, "bold")).pack(side="left", padx=2)
    return box


# ------------------------- FORMULARIO GENÉRICO -------------------------
class FormDialog(ctk.CTkToplevel):
    """Ventana con campos. campos = [dict(k, label, tipo, opciones, valor)]
    tipo: 'texto' | 'clave' | 'combo' | 'check' | 'largo'
    on_ok(datos) regresa un texto de error o None si todo salió bien."""
    def __init__(self, master, titulo_txt, campos, on_ok, boton_txt="Guardar"):
        super().__init__(master)
        self.title(titulo_txt)
        self.geometry(f"440x{min(760, 170 + 74 * len(campos))}")
        self.on_ok, self.w = on_ok, {}
        self.after(100, self.grab_set)
        titulo(self, titulo_txt, 22).pack(anchor="w", padx=30, pady=(22, 8))
        body = ctk.CTkScrollableFrame(self, fg_color="transparent")
        body.pack(fill="both", expand=True, padx=20)
        for c in campos:
            tipo, val = c.get("tipo", "texto"), c.get("valor")
            if tipo == "check":
                v = ctk.CTkCheckBox(body, text=c["label"], text_color=INK)
                if val:
                    v.select()
                v.pack(anchor="w", padx=10, pady=8)
                self.w[c["k"]] = v
                continue
            ctk.CTkLabel(body, text=c["label"], text_color=MUTED).pack(anchor="w", padx=10)
            if tipo == "combo":
                v = ctk.CTkComboBox(body, values=c["opciones"], height=40, state="readonly",
                                    corner_radius=8, border_width=0, fg_color=CHIP, button_color=CHIP,
                                    dropdown_fg_color=CARD)
                v.set(val if val in c["opciones"] else (c["opciones"][0] if c["opciones"] else ""))
            elif tipo == "largo":
                v = ctk.CTkTextbox(body, height=80, corner_radius=8, fg_color=CHIP, border_width=0)
                if val:
                    v.insert("1.0", str(val))
            else:
                v = entrada(body, c.get("ph", ""), width=360, show="•" if tipo == "clave" else None, valor=val)
            v.pack(fill="x", padx=10, pady=(0, 8))
            self.w[c["k"]] = v
        self.err = ctk.CTkLabel(self, text="", text_color=RED, wraplength=380)
        self.err.pack(pady=4)
        boton(self, boton_txt, self.ok, height=46, corner_radius=8).pack(fill="x", padx=30, pady=(0, 18))

    def datos(self):
        d = {}
        for k, v in self.w.items():
            if isinstance(v, ctk.CTkCheckBox):
                d[k] = bool(v.get())
            elif isinstance(v, ctk.CTkTextbox):
                d[k] = v.get("1.0", "end").strip()
            else:
                d[k] = v.get().strip()
        return d

    def ok(self):
        error = self.on_ok(self.datos())
        if error:
            self.err.configure(text=error)
        else:
            self.destroy()


# ------------------------- RECIBO -------------------------
def build_receipt(d):
    """Recibo en texto (para guardar .txt). d: ver ReceiptWindow."""
    t, W = d["cuenta"], 40
    sep, dbl = "-" * W, "=" * W
    L = [APP_NAME.center(W), "Recibo de consumo".center(W), sep,
         f"Folio  : {t.folio}",
         f"Fecha  : {d['fecha']}",
         f"Orden  : #{t.id_orden}",
         f"Mesa   : {d['mesa']}",
         f"Atendió: {d['mesero']}", sep,
         f"{'CANT':<5}{'DESCRIPCIÓN':<23}{'IMPORTE':>12}", sep]
    for l in d["lineas"]:
        nom = textwrap.wrap(l.nombre, 23) or [""]
        L.append(f"{l.cantidad:<5}{nom[0]:<23}{money(l.importe):>12}")
        L += [f"{'':<5}{x}" for x in nom[1:]]
    pct = t.propina_pct
    L += [sep, f"{'Subtotal':<22}{money(t.subtotal):>18}"]
    if t.monto_descuento:
        L.append(f"{'Descuento (%d%%)' % t.descuento_pct:<22}{'-' + money(t.monto_descuento):>18}")
    L += [f"{('Propina (%d%%)' % pct) if pct else 'Propina':<22}{money(t.monto_propina):>18}",
          dbl, f"{'TOTAL':<22}{money(t.total):>18}", dbl,
          f"Forma de pago: {d['detalle']}"]
    if d.get("recibido"):
        L += [f"{'Recibido':<22}{money(d['recibido']):>18}",
              f"{'Cambio':<22}{money(float(d['recibido']) - float(t.total)):>18}"]
    if d.get("factura"):
        fa = d["factura"]
        L += [sep, "FACTURA".center(W), f"Folio : {fa.folio}", f"RFC   : {fa.rfc}",
              f"Nombre: {fa.razon_social}", f"Uso   : {fa.uso_cfdi}"]
    L += ["", "¡Gracias por su visita!".center(W)]
    return "\n".join(L)


class ReceiptWindow(ctk.CTkToplevel):
    """Resumen de cuenta: etiquetas a la izquierda, montos a la derecha, Total en negritas.
    d = {cuenta, lineas, detalle, recibido, fecha, mesa, mesero, on_factura(opcional), aviso(opcional)}"""
    def __init__(self, master, d):
        super().__init__(master)
        self.title("Recibo")
        self.geometry("420x760")
        self.d = d
        self.after(100, self.grab_set)
        paper = ctk.CTkScrollableFrame(self, fg_color="#ffffff", corner_radius=14)
        paper.pack(padx=20, pady=(20, 10), fill="both", expand=True)
        self.paper = paper

        t = d["cuenta"]
        if d.get("aviso"):          # notificación: "pago registrado", "se le envió el recibo a…"
            ctk.CTkLabel(paper, text="🔔  " + d["aviso"], fg_color="#d9f7e8", text_color="#047857",
                         corner_radius=10, font=(F, 13, "bold"), wraplength=320,
                         justify="left").pack(fill="x", padx=12, pady=(12, 0), ipady=8)
        logo(paper, INK, 22).pack(pady=(16, 0))
        ctk.CTkLabel(paper, text="Recibo de consumo", text_color="#6b7280").pack(pady=(0, 8))
        self.row("Folio", t.folio, size=12)
        self.row("Fecha", d["fecha"], size=12)
        self.row("Orden", f"#{t.id_orden}", size=12)
        self.row("Mesa", str(d["mesa"]), size=12)
        self.row("Atendió", d["mesero"], size=12)
        self.line()
        for l in d["lineas"]:
            self.row(f"{l.cantidad} × {l.nombre}", money(l.importe), color=INK)
        self.line()
        self.row("Subtotal", money(t.subtotal))
        if t.monto_descuento:
            self.row(f"Descuento ({t.descuento_pct}%)", "-" + money(t.monto_descuento))
        self.row(f"Propina ({t.propina_pct}%)" if t.propina_pct else "Propina", money(t.monto_propina))
        self.line()
        self.row("Total", money(t.total), bold=True, size=22)
        self.line()
        self.row("Forma de pago", d["detalle"], size=13)
        if d.get("recibido"):
            self.row("Recibido", money(d["recibido"]), size=13)
            self.row("Cambio", money(float(d["recibido"]) - float(t.total)), bold=True, size=15)
        self.fin = ctk.CTkLabel(paper, text="¡Gracias por su visita!", text_color="#6b7280")
        self.fin.pack(pady=(14, 16))

        btns = ctk.CTkFrame(self, fg_color="transparent")
        btns.pack(pady=(0, 16))
        if d.get("on_factura"):
            self.btn_fact = boton(btns, "Pedir factura", self.pedir_factura, oscuro=False, height=32)
            self.btn_fact.pack(side="left", padx=6)
        boton(btns, "Guardar .txt", self.guardar, oscuro=False, height=32).pack(side="left", padx=6)
        boton(btns, "Cerrar", self.destroy, height=32).pack(side="left", padx=6)

    def row(self, label, value, bold=False, size=14, color="#6b7280"):
        f = ctk.CTkFrame(self.paper, fg_color="transparent")
        f.pack(fill="x", padx=16, pady=3)
        font = (F, size, "bold" if bold else "normal")
        ctk.CTkLabel(f, text=label, font=font, text_color=INK if bold else color,
                     wraplength=250, justify="left", anchor="w").pack(side="left")
        ctk.CTkLabel(f, text=value, font=font, text_color=INK).pack(side="right")

    def line(self):
        ctk.CTkFrame(self.paper, height=1, fg_color="#e5e7eb").pack(fill="x", padx=16, pady=8)

    def pedir_factura(self):
        def ok(datos):
            fa, error = self.d["on_factura"](datos["uso"][:3])
            if error:
                return error
            self.d["factura"] = fa
            self.fin.pack_forget()
            self.line()
            ctk.CTkLabel(self.paper, text="Factura", font=(F, 16, "bold"), text_color=INK).pack(pady=(4, 2))
            self.row("Folio", fa.folio, size=12)
            self.row("RFC", fa.rfc, size=12)
            self.row("Razón social", fa.razon_social, size=12)
            self.row("Uso CFDI", fa.uso_cfdi, size=12)
            self.fin.pack(pady=(14, 16))
            self.btn_fact.configure(state="disabled", text="Factura emitida")
            return None
        FormDialog(self, "Pedir factura", [dict(k="uso", label="Uso del CFDI", tipo="combo",
                                                opciones=USOS_CFDI)], ok, "Emitir factura")

    def guardar(self):
        f = filedialog.asksaveasfilename(defaultextension=".txt", initialfile=f"recibo_{self.d['cuenta'].folio}.txt")
        if f:
            with open(f, "w", encoding="utf-8") as fh:
                fh.write(build_receipt(self.d))


# ------------------------- DIÁLOGO DE PAGO -------------------------
class PayDialog(ctk.CTkToplevel):
    def __init__(self, master, total, on_pagar):
        super().__init__(master)
        self.on_pagar, self.total, self.metodo = on_pagar, total, "Efectivo"
        self.title("Cobrar cuenta")
        self.geometry("420x480")
        self.after(100, self.grab_set)
        ctk.CTkLabel(self, text="Total a pagar", text_color=MUTED).pack(pady=(24, 0))
        ctk.CTkLabel(self, text=money(total), font=(F, 36, "bold"), text_color=INK).pack()
        Chips(self, ["Efectivo", "Tarjeta"], self.set_metodo).pack(pady=18)
        self.box = ctk.CTkFrame(self, fg_color="transparent")
        self.box.pack(fill="x", padx=40)
        self.err = ctk.CTkLabel(self, text="", text_color=RED)
        self.err.pack(pady=4)
        boton(self, f"Confirmar pago · {money(total)}", self.confirmar, height=50, corner_radius=8,
              font=(F, 15, "bold")).pack(padx=40, fill="x")
        self.draw()

    def set_metodo(self, v):
        self.metodo = v
        self.draw()

    def entry(self, ph, show=None):
        e = entrada(self.box, ph, show=show)
        e.pack(fill="x", pady=5)
        return e

    def draw(self):
        limpiar(self.box)
        self.err.configure(text="")
        if self.metodo == "Tarjeta":
            self.num = self.entry("Número de tarjeta (16 dígitos)")
            self.exp = self.entry("Vencimiento (MM/AA)")
            self.nip = self.entry("NIP (4 dígitos)", show="•")
        else:
            self.rec = self.entry("Efectivo recibido (opcional)")

    def confirmar(self):
        recibido = ultimos4 = None
        if self.metodo == "Tarjeta":
            num = re.sub(r"\D", "", self.num.get())
            if len(num) != 16:
                return self.err.configure(text="Escribe el número de tarjeta completo (16 dígitos)")
            if not re.fullmatch(r"\d{2}/\d{2}", self.exp.get().strip()):
                return self.err.configure(text="Escribe el vencimiento completo (MM/AA)")
            if not re.fullmatch(r"\d{4}", self.nip.get().strip()):
                return self.err.configure(text="Escribe el NIP completo (4 dígitos)")
            ultimos4 = num[-4:]                       # nunca se guarda el número completo
            detalle = f"Tarjeta ****{ultimos4}"
        else:
            detalle = "Efectivo"
            if self.rec.get().strip():
                try:
                    recibido = float(self.rec.get().replace(",", ""))
                except ValueError:
                    return self.err.configure(text="El monto recibido no es válido")
                if recibido < self.total:
                    return self.err.configure(text="El efectivo recibido no cubre el total")
        self.destroy()
        self.on_pagar(FORMA_PAGO[self.metodo], detalle, recibido, ultimos4)


def confirmar(titulo_txt, texto):
    return messagebox.askyesno(titulo_txt, texto)
