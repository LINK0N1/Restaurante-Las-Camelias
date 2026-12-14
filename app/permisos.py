"""Permisos de cada rol. Es la MISMA lista que sql/05_usuarios.sql:
el panel del administrador la usa al crear un usuario nuevo.
Si cambian una, cambien la otra."""

PERMISOS = {
    "gerente": [
        "GRANT SELECT, INSERT, UPDATE ON SCHEMA::personal TO {u}",
        "GRANT SELECT, INSERT, UPDATE ON SCHEMA::menu TO {u}",
        "GRANT EXECUTE ON SCHEMA::personal TO {u}",
        "GRANT EXECUTE ON SCHEMA::menu TO {u}",
        "GRANT SELECT ON SCHEMA::pedidos TO {u}",
        "GRANT SELECT ON SCHEMA::reservaciones TO {u}",
        "GRANT EXECUTE ON pedidos.sp_corte_caja TO {u}",
        "GRANT EXECUTE ON seguridad.sp_mi_usuario TO {u}"
    ],
    "mesero": [
        "GRANT EXECUTE ON seguridad.sp_mi_usuario TO {u}",
        "GRANT EXECUTE ON pedidos.sp_mesas_mesero TO {u}",
        "GRANT EXECUTE ON reservaciones.sp_reservaciones_hoy TO {u}",
        "GRANT EXECUTE ON pedidos.sp_abrir_mesa TO {u}",
        "GRANT EXECUTE ON pedidos.sp_orden_de_mesa TO {u}",
        "GRANT EXECUTE ON pedidos.sp_agregar_platillo TO {u}",
        "GRANT EXECUTE ON pedidos.sp_quitar_platillo TO {u}",
        "GRANT EXECUTE ON pedidos.sp_detalle_orden TO {u}",
        "GRANT EXECUTE ON pedidos.sp_cancelar_orden TO {u}",
        "GRANT EXECUTE ON pedidos.sp_cobrar TO {u}",
        "GRANT EXECUTE ON pedidos.sp_solicitar_factura TO {u}",
        "GRANT EXECUTE ON personal.sp_solicitar_permiso TO {u}",
        "GRANT EXECUTE ON personal.sp_mis_permisos TO {u}",
        "GRANT SELECT ON menu.vw_menu_aprobado TO {u}",
        "GRANT SELECT ON pedidos.cuenta TO {u}",
        "GRANT SELECT ON pedidos.forma_pago TO {u}"
    ],
    "cliente": [
        "GRANT EXECUTE ON seguridad.sp_mi_usuario TO {u}",
        "GRANT EXECUTE ON pedidos.sp_mesas_libres TO {u}",
        "GRANT EXECUTE ON pedidos.sp_abrir_mesa TO {u}",
        "GRANT EXECUTE ON pedidos.sp_mi_orden TO {u}",
        "GRANT EXECUTE ON pedidos.sp_agregar_platillo TO {u}",
        "GRANT EXECUTE ON pedidos.sp_quitar_platillo TO {u}",
        "GRANT EXECUTE ON pedidos.sp_detalle_orden TO {u}",
        "GRANT EXECUTE ON pedidos.sp_cancelar_orden TO {u}",
        "GRANT EXECUTE ON pedidos.sp_cobrar TO {u}",
        "GRANT EXECUTE ON pedidos.sp_solicitar_factura TO {u}",
        "GRANT EXECUTE ON pedidos.sp_mis_consumos TO {u}",
        "GRANT EXECUTE ON reservaciones.sp_crear_reservacion TO {u}",
        "GRANT EXECUTE ON reservaciones.sp_cancelar_reservacion TO {u}",
        "GRANT EXECUTE ON reservaciones.sp_mis_reservaciones TO {u}",
        "GRANT EXECUTE ON reservaciones.sp_mis_datos TO {u}",
        "GRANT EXECUTE ON reservaciones.sp_actualizar_mis_datos TO {u}",
        "GRANT SELECT ON menu.vw_menu_aprobado TO {u}"
    ]
}