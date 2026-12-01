#!/usr/bin/env python3
"""Prepara un local de demostración y comprueba el acceso Worker en Railway."""

import getpass
import json
import re
import sys
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import HTTPRedirectHandler, Request, build_opener

API = "https://project-backend-api-production-94da4e71.up.railway.app/api/v1"
HINTS = {
    "PLAN_LIMIT_REACHED": "Reutiliza un local o equipo de prueba que ya exista.",
    "WORKER_ALREADY_REGISTERED": "El DNI ya está registrado. Usa el local donde figura o un DNI de prueba disponible.",
    "ACCOUNT_NOT_ACTIVE": "La cuenta está inactiva. El encargado puede activarla.",
    "ACCOUNT_LOCKED": "El acceso está bloqueado temporalmente. El encargado puede restablecer el PIN.",
    "UNAUTHENTICATED": "Revisa las credenciales o vuelve a obtener una sesión válida.",
}


class DemoError(Exception):
    pass


class NoRedirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def request(method, path, body=None, token=None):
    headers = {"Accept": "application/json"}
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = Request(API + path, data=data, headers=headers, method=method)

    try:
        with build_opener(NoRedirects()).open(req, timeout=20) as response:
            return json.load(response)
    except HTTPError as error:
        try:
            code = json.load(error).get("errorCode")
        except (ValueError, AttributeError):
            code = None
        finally:
            error.close()

        hint = HINTS.get(code, "") if isinstance(code, str) else ""
        raise DemoError(f"{method} {path}: HTTP {error.code}. {hint}".strip()) from None
    except (URLError, TimeoutError):
        raise DemoError(
            f"{method} {path}: no se recibió una respuesta. "
            "Vuelve a ejecutar el asistente con los mismos nombres para revisar los registros existentes."
        ) from None
    except ValueError:
        raise DemoError(f"{method} {path}: la API devolvió una respuesta inesperada.") from None


def resources(path, token):
    page = 1
    while True:
        result = request("GET", f"{path}?page={page}&pageSize=100", token=token)
        yield from result["items"]
        if not result["hasMore"]:
            return
        page += 1


def ensure_named(path, label, default_name, token, extra_fields=None):
    name = input(f"{label} [{default_name}]: ").strip() or default_name
    matches = [item for item in resources(path, token) if item["name"].casefold() == name.casefold()]
    if len(matches) > 1:
        raise DemoError(f"Hay varios registros con el nombre indicado para {label.lower()}. Elige un nombre único.")
    if matches:
        print(f"{label} reutilizado.")
        return matches[0]["id"]
    body = {"name": name}
    if extra_fields is not None:
        body.update(extra_fields())
    result = request("POST", path, body=body, token=token)
    print(f"{label} creado.")
    return result["id"]


def store_address():
    address = input("Dirección de prueba [Local de demostración]: ").strip()
    return {"address": address or "Local de demostración"}


def prepare():
    email = input("Correo de la cuenta Manager: ").strip()
    if not email:
        raise DemoError("Ingresa el correo de la cuenta Manager.")
    manager_token = request("POST", "/auth/sign-in", {
        "email": email,
        "password": getpass.getpass("Contraseña Manager: "),
    })["token"]

    store_id = ensure_named("/stores", "Local", "ElectroLink Demo", manager_token, store_address)
    store_path = f"/stores/{quote(store_id, safe='')}"
    area_id = ensure_named(f"{store_path}/areas", "Área", "Cocina demo", manager_token)
    area_path = f"{store_path}/areas/{quote(area_id, safe='')}"
    equipment_id = ensure_named(f"{area_path}/equipment", "Equipo", "Freidora demo", manager_token)

    dni = input("DNI del Worker de prueba (8 dígitos): ").strip()
    if not re.fullmatch(r"[0-9]{8}", dni):
        raise DemoError("El DNI debe tener 8 dígitos.")
    workers_path = f"{store_path}/workers"
    workers = request("GET", workers_path, token=manager_token)
    worker = next((item for item in workers if item["dni"] == dni), None)
    if worker is not None and worker["status"] != "ACTIVE":
        raise DemoError("El Worker está suspendido. Actívalo desde Scalar para continuar.")
    if worker is not None and worker["isLocked"]:
        raise DemoError("El Worker está bloqueado. Restablece su PIN desde Scalar para continuar.")

    if worker is None:
        name = input("Nombre del Worker de prueba: ").strip()
        if not 2 <= len(name) <= 120:
            raise DemoError("El nombre debe tener entre 2 y 120 caracteres.")
    pin = getpass.getpass("PIN del Worker (4 dígitos): ")
    if not re.fullmatch(r"[0-9]{4}", pin):
        raise DemoError("El PIN debe tener 4 dígitos.")
    if worker is None:
        if pin != getpass.getpass("Confirma el PIN: "):
            raise DemoError("Los PIN ingresados no coinciden.")
        request("POST", workers_path, {"dni": dni, "fullName": name, "pin": pin}, manager_token)
        print("Cuenta Worker creada.")
    else:
        print("Cuenta Worker reutilizada.")

    session = request("POST", "/auth/worker/sign-in", {"dni": dni, "pin": pin})
    if session["storeId"] != store_id or session["role"].upper() != "WORKER":
        raise DemoError("El inicio de sesión no devolvió un Worker del local preparado.")
    layout = request("GET", "/workers/me/areas", token=session["token"])
    visible = any(
        area["areaId"] == area_id and any(item["equipmentId"] == equipment_id for item in area["equipment"])
        for area in layout["areas"]
    )
    alerts = request("GET", "/workers/me/alerts/active", token=session["token"])
    if layout["storeId"] != store_id or not visible or alerts["storeId"] != store_id:
        raise DemoError("El Worker todavía no ve el equipo o las alertas del local preparado.")

    print("\nAcceso Worker, equipo y consulta de alertas verificados.")
    print(f"storeId: {store_id}\nareaId: {area_id}\nequipmentId: {equipment_id}")
    print("Abre Flutter e ingresa con el DNI y PIN del Worker.")


def main():
    if not sys.stdin.isatty():
        print("Ejecuta el asistente en una terminal interactiva para ocultar las credenciales.", file=sys.stderr)
        return 1
    try:
        prepare()
        return 0
    except DemoError as error:
        print(error, file=sys.stderr)
    except (KeyError, TypeError, AttributeError):
        print("La respuesta de Railway no coincide con el contrato esperado.", file=sys.stderr)
    except (KeyboardInterrupt, EOFError):
        print("\nPreparación cancelada.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
