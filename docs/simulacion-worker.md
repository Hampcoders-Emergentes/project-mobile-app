# Simulación del flujo Worker en Railway

## Preparar el local desde tu cuenta Manager

Ejecuta desde la raíz del proyecto en una terminal interactiva.

```sh
python3 scripts/preparar_demo_worker.py
```

Ingresa el correo y la contraseña de la cuenta Manager que acabas de crear. El asistente solicita los nombres de un local, un área y un equipo de demostración. Después permite crear un Worker con un DNI de prueba de ocho dígitos y un PIN de cuatro. Usa un DNI de prueba que tu equipo pueda usar en Railway y un PIN sin cuatro dígitos iguales ni una secuencia ascendente o descendente.

El asistente oculta la contraseña y el PIN, conserva los tokens durante la ejecución y reutiliza los registros que coinciden por nombre o DNI en el local elegido. Si ya existe un local de prueba, ingresa su nombre. Si una petición se interrumpe, vuelve a ejecutar el comando con los mismos datos. El plan básico admite un local. [Contrato de locales y dispositivos](https://github.com/Hampcoders-Emergentes/project-mobile-app/blob/main/docs/backend/frontend-integration/api/store-management/stores-devices.md)

Al finalizar, el asistente comprueba que el Worker puede entrar con su DNI y PIN, que su sesión corresponde al local elegido y que puede consultar el equipo y las alertas.

## Probar la app Flutter

1. Ejecuta `flutter pub get` y `flutter run` desde la raíz. La app se conecta a Railway por defecto. Para Chrome, usa el [perfil web del README](../README.md#probar-en-chrome-con-railway) que inicia la app en `http://localhost:4200`.
2. Ingresa con el DNI y PIN del Worker de prueba.
3. Abre **Equipos**, busca el equipo creado y confirma que pertenece al área de prueba.
4. Desde el equipo, abre **Reportar anomalía**. Elige **Ruido inusual** y escribe una descripción que empiece con `[SIMULACIÓN]`. Envía el reporte solo en el local de prueba.
5. Comprueba el mensaje de confirmación y vuelve a **Alertas**. La aplicación actualiza la consulta al volver. También puedes usar **Actualizar datos** en la barra superior.

El reporte manual permite verificar todo el recorrido móvil con los registros del backend, incluso si todavía no hay un dispositivo asociado.

En **Turno**, agrega notas opcionales y pulsa **Registrar cierre**. Tras la confirmación, revisa el resumen y pulsa **Volver a alertas**. Si el envío se interrumpe, vuelve a **Turno** y pulsa **Reintentar cierre**. Flutter reenvía la misma fecha, notas y clave de idempotencia.

## Alternativa en Scalar

Usa [Scalar](https://project-backend-api-production-94da4e71.up.railway.app/scalar/v1) con estas rutas. En los ejemplos, los identificadores se obtienen del campo `id` de cada respuesta de creación.

| Paso | Petición | Datos |
| --- | --- | --- |
| 1 | `POST /api/v1/auth/sign-in` | `email` y `password` del Manager. Copia el campo `token` de la respuesta. |
| 2 | `GET /api/v1/stores` | Bearer del Manager. Selecciona el local de prueba si ya existe. |
| 3 | `POST /api/v1/stores` | Bearer del Manager y `{"name":"ElectroLink Demo","address":"Local de demostración"}`. Guarda el `storeId`. |
| 4 | `POST /api/v1/stores/{storeId}/areas` | Bearer del Manager y `{"name":"Cocina demo"}`. Guarda el `areaId`. |
| 5 | `POST /api/v1/stores/{storeId}/areas/{areaId}/equipment` | Bearer del Manager y `{"name":"Freidora demo"}`. Guarda el `equipmentId`. |
| 6 | `POST /api/v1/stores/{storeId}/workers` | Bearer del Manager y `dni`, `fullName` y `pin` del trabajador. |
| 7 | `POST /api/v1/auth/worker/sign-in` | `dni` y `pin` como texto. Copia el `token` de la respuesta Worker. |
| 8 | `GET /api/v1/workers/me/areas` y `GET /api/v1/workers/me/alerts/active` | Bearer del Worker. Comprueba el local, el equipo y las alertas. |

Las dos peticiones de inicio de sesión se ejecutan con el campo Bearer vacío. Si el Worker está suspendido, el Manager puede activarlo con `POST /api/v1/stores/{storeId}/workers/{workerId}/activation`. Para cambiar el PIN y quitar el bloqueo, usa `PUT /api/v1/stores/{storeId}/workers/{workerId}/pin` con `{"pin":"<nuevo PIN>"}`. [Documentación de cuentas Worker](https://github.com/Hampcoders-Emergentes/project-mobile-app/blob/main/docs/backend/frontend-integration/api/iam/users-workers-audit.md)

Si quieres comprobar la atribución de incidentes por turno, programa una asignación desde `POST /api/v1/stores/{storeId}/shifts/assignments` con el Bearer del Manager, el DNI en `workerCode`, `workerName`, `role: "OPERATIONAL_STAFF"` y `startsAt` y `endsAt` con zona horaria. [Contrato de turnos](https://github.com/Hampcoders-Emergentes/project-mobile-app/blob/main/docs/backend/frontend-integration/api/store-management/shifts-panel-safety.md)

## Opcional. Probar telemetría con Wokwi

1. Registra un dispositivo para el local de prueba con `POST /api/v1/stores/{storeId}/devices`, el Bearer del Manager y un `serialNumber` exclusivo. Guarda `device.id` y `deviceKey` de la respuesta.
2. Vincúlalo con `POST /api/v1/stores/{storeId}/areas/{areaId}/equipment/{equipmentId}/device-binding`, el Bearer del Manager y `{"deviceId":"<device.id>"}`.
3. Configura Railway y la nueva `deviceKey` en una copia de uso exclusivo del proyecto Wokwi. El dispositivo envía sus lecturas a `POST /api/v1/devices/me/readings` con `X-Device-Key`. Mantén la clave fuera del proyecto público compartido.
4. Abre **Alertas** con la sesión del Worker activa y genera una fuga crítica en tu copia de Wokwi. El incidente debe aparecer sin pulsar **Actualizar**. En el navegador, toca **Activar sonido** en el aviso. Las detecciones adicionales deben actualizar el mismo incidente sin reiniciar la alarma.
5. Detén la condición simulada y resuelve el último incidente de fuga crítica desde el flujo autorizado del backend. La app debe quitar el aviso y detener el sonido al recibir la resolución.
6. Interrumpe la conexión del navegador y comprueba que aparece **Conexión en vivo interrumpida** con los últimos datos disponibles. Al reconectar, la app vuelve a consultar el backend. También consulta cada 30 segundos como respaldo.

[Proyecto Wokwi de referencia](https://wokwi.com/projects/481795850005609473) · [Contrato de telemetría ESP32](https://github.com/Hampcoders-Emergentes/project-mobile-app/blob/main/docs/backend/frontend-integration/integrations/esp32-ingestion.md)
