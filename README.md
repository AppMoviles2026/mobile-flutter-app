# CollabPro Flutter — DDD e integración real

Aplicación Flutter de CollabPro para empresas y creadores, basada en el cliente Android de Kotlin. **Registro, acceso, recuperación, perfil del creador, redes sociales, campañas, postulaciones propias y paneles consumen el backend REST.** El rol lo determina el servidor y la sesión JWT se guarda en almacenamiento seguro. Las campañas se gestionan con UUID del servidor y los borradores se guardan cifrados por cuenta.

## Recorridos y cobertura

| Historias | Pantallas | Integración |
|---|---|---|
| US-01–US-08 | Bienvenida ES/EN, propuesta para empresas y creadores, cómo funciona, contacto y elección de registro | Informativo. El contacto es una vista previa |
| US-09–US-11 | Registro de empresa y creador, inicio de sesión y recuperación | API REST |
| US-12–US-14 | Cuenta empresarial, perfil del creador y autorización de redes sociales | API REST. La cuenta empresarial muestra nombre, tipo y estado |
| US-15–US-16 | Campañas propias, creación, borradores, requisitos, entregables, compensación y publicación | API REST |
| US-17–US-19 | Búsqueda con filtros y paginación, detalle de campaña, envío, edición y cancelación de postulaciones | API REST |
| US-20–US-25 | Evaluación de postulantes, acuerdos, colaboraciones, entregables e incidencias | Prototipo |
| US-26–US-28 | Medios de pago, planes, suscripciones y compensación | Prototipo |
| US-29–US-30 | Resultados, evidencia manual, atribución e historial | Prototipo |

## Estructura

Los contextos `identity`, `campaign`, `collaboration`, `billing` y `performance` están en `lib/features`. La organización por funcionalidades toma como referencia [EasyMovie Flutter](https://github.com/upc-pre-202620-1acc0238-4950/easymovie-mobile-flutter).

- `domain` define entidades, reglas y contratos de repositorio.
- `application` coordina casos de uso, como restaurar la sesión, preparar campañas y gestionar postulaciones.
- `infrastructure` implementa los adaptadores REST, el mapeo de datos, el almacenamiento seguro y los repositorios de demostración.
- `presentation` contiene pantallas y ViewModels con `ChangeNotifier`.
- `lib/app` reúne las dependencias por constructor y la navegación según el rol autenticado. `lib/core` contiene los componentes compartidos.

La creación registra la clave de idempotencia y el ID remoto en el borrador. El envío de postulaciones conserva su clave de reintento durante la sesión. Las ediciones y cancelaciones incluyen la versión de la postulación.

## Ejecutar con el backend de Azure

Requiere Flutter 3.50 con Dart 3.14. Para Android, inicia un emulador o conecta un teléfono. La compilación de depuración usa la misma URL configurada para el cliente Kotlin, `http://40.75.23.68:8081/api/v1/`. Puedes revisar los endpoints en [Swagger de CollabPro](http://40.75.23.68:8081/swagger-ui/index.html).

```powershell
flutter pub get
flutter run
```

El tipo de cuenta se elige al registrarse. El registro lleva al inicio de sesión. Si la app se reinicia, verifica la sesión guardada con `GET accounts/me`. Las redes sociales requieren que el servidor tenga configuradas las credenciales del proveedor.

Para distribuir la app, configura un endpoint HTTPS. La URL se puede sobrescribir con `API_BASE_URL`.

```powershell
flutter build apk --dart-define=API_BASE_URL=https://tu-dominio/api/v1/
```

### Backend local

En la carpeta `platform` del proyecto original, ejecuta `docker compose up --build -d`. Luego, desde el proyecto Flutter:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8081/api/v1/
```

En un teléfono físico, usa la IP del equipo que aloja el backend. Compose carga las cuentas de demostración documentadas en el README de `platform`. Los correos de recuperación locales se consultan en Mailpit en `http://localhost:8025`.

## Vista previa web y verificación

Para una vista web local con Azure, sirve la compilación de depuración con un proxy bajo el mismo origen. El servidor de Azure devuelve 401 a la solicitud CORS de inicio de sesión. Se requiere Node.js para este ejemplo.

```powershell
flutter build web --debug
npx --yes http-server build/web -a 127.0.0.1 -p 8767 -c-1 -P http://40.75.23.68:8081
```

Abre [CollabPro web](http://127.0.0.1:8767/). Los enlaces profundos de recuperación y OAuth se pueden probar en la app móvil.

```powershell
flutter analyze
flutter test
flutter build apk --debug
```
