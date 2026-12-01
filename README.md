# ElectroLink móvil · Personal del local

Aplicación Flutter para el personal operativo y de limpieza. El flujo principal permite iniciar sesión con DNI y PIN, consultar las alertas activas, buscar equipos por área y reportar una anomalía del local asignado.

## Ejecutar

```sh
flutter pub get
flutter run
```

La app usa Railway por HTTPS de forma predeterminada. Para usar otro entorno, pasa `--dart-define=API_BASE_URL=<raíz-del-host>` sin el sufijo `/api/v1`. La cuenta `Worker` debe estar aprovisionada por el encargado en el entorno elegido.

### Probar en Chrome con Railway

En VS Code, selecciona **ElectroLink · Chrome Worker (Railway)** en **Ejecutar y depurar**. Desde una terminal, usa:

```sh
flutter run -d chrome --web-hostname=localhost --web-port=4200
```

Abre `http://localhost:4200`. Railway autoriza ese origen. Flutter selecciona un puerto al azar si omites `--web-port`, y el navegador bloquea el acceso a la API por CORS desde ese origen. [Solicitudes de comprobación CORS](https://developer.mozilla.org/en-US/docs/Glossary/Preflight_request)

## Preparar la simulación

Si acabas de crear tu cuenta `Manager` en Railway, ejecuta `python3 scripts/preparar_demo_worker.py` desde la raíz. El asistente prepara el local, el área, el equipo y la cuenta `Worker` y comprueba que el trabajador puede ingresar y consultar sus datos. La guía incluye la alternativa en Scalar y la prueba opcional con Wokwi. [Guía de simulación](docs/simulacion-worker.md)

## Arquitectura

- **`worker_auth`** contiene el contrato `WorkerAuthRepository`, la autenticación con la API y la persistencia segura de los tokens. El PIN se usa durante el ingreso.
- **`worker_monitoring`** contiene el contrato `WorkerMonitoringRepository`, los modelos de áreas, equipos y alertas, el adaptador HTTPS y la pantalla del local. La pantalla depende del controlador y de modelos Dart.
- **`worker_reports`** contiene el formulario y el contrato `WorkerReportRepository`. El adaptador HTTPS devuelve si el reporte quedó registrado como incidente nuevo o se adjuntó a uno abierto.
- **`worker_shifts`** registra el cierre de turno con las notas opcionales del trabajador. La app conserva la solicitud pendiente y su clave de idempotencia hasta que el trabajador revisa la confirmación y vuelve a Alertas.
- **`lib/main.dart`** crea los adaptadores y los inyecta. Una futura fuente BLE, MQTT o local puede implementar el contrato de monitoreo sin modificar la pantalla. Cada implementación debe respetar el local de la sesión y reportar los fallos de lectura.

Las alertas y los equipos se cargan de forma independiente. La verificación de limpieza requiere permisos que la API todavía reserva al encargado. El estado de limpieza se muestra como sin verificar.

La pantalla aplica las alertas de SignalR en `/hubs/alerts` por ID y secuencia, y retira las que se resuelven. Consulta la lista al iniciar, al reconectar y cada 30 segundos. Si se interrumpe la conexión en vivo, indica que los datos pueden estar desactualizados. Una fuga crítica activa la alarma mientras la app está abierta. En el navegador, toca **Activar sonido** en la primera fuga de la sesión.

## Navegación del operario

**Inicio** muestra primero las alertas y reúne las tareas del turno. En **Equipos** puedes buscar por nombre o área, filtrar los equipos con alertas y abrir un reporte con el equipo seleccionado. **Reportar** guía la selección del equipo, la observación y la descripción. **Turno** muestra el recuento disponible y permite dejar una nota para quien sigue.

## Vistas de referencia

| Simulación web | Aplicación Flutter |
| --- | --- |
| Acceso con turno, teclado y NFC | Acceso con DNI y PIN mediante el teclado del teléfono. |
| Equipos y semáforo | Alertas prioritarias y buscador de equipos agrupados por área. |
| Verificar | Aviso de seguridad para limpieza sin verificar. |
| Reportar | Equipo, observación y descripción, con confirmación del servidor. |
| Protocolos | Pendiente de contenido autorizado para el trabajador. |
| Bitácora y consumo | Pendiente de un contrato de historial para el trabajador. |
| Cierre de turno | Pestaña **Turno** con notas, envío y confirmación del registro. |

[Simulación de referencia](https://jovial-cucurucho-2764d3.netlify.app/)

```sh
flutter analyze
flutter test
flutter build bundle --debug
```

El prototipo de titular puede iniciarse con `flutter run -t lib/staff_trial_app.dart`.

- [Flujo móvil del backend](https://github.com/Hampcoders-Emergentes/project-mobile-app/blob/main/docs/backend/frontend-integration/flows/02-mobile-worker-shift.md)
- [Contrato desplegado en Scalar](https://project-backend-api-production-94da4e71.up.railway.app/scalar/v1)
