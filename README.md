# CollabPro Flutter — DDD e integración real

Cliente Flutter de CollabPro para empresas y creadores de contenido. La actualización sigue la rama [develop del proyecto Kotlin](https://github.com/AppMoviles2026/mobile-app/tree/develop), hasta el commit `838b9e7`, verificado el 28 de noviembre de 2026.

**Registro, acceso, recuperación, perfiles de empresa y creador, redes sociales, campañas, postulaciones propias y evaluación empresarial consumen el backend REST.** El perfil empresarial permite editar los datos del negocio con control de versión. Ante un conflicto conserva el formulario y permite usar la versión guardada o reaplicar las ediciones. La evaluación permite consultar perfiles y seleccionar o rechazar postulantes.

Desde **Colaborar** se consultan acuerdos, colaboraciones, entregas, revisiones, incidencias e historial. Las entregas y evidencias admiten enlaces y archivos JPG, PNG o PDF de hasta 10 MB. La creación de campañas y las operaciones con reintentos conservan sus identificadores para verificar el resultado.

## Recorridos y cobertura

| Historias | Pantallas |
|---|---|
| US-01–US-08 | Bienvenida ES/EN, propuesta para empresas y creadores, cómo funciona y elección de registro |
| US-09–US-11 | Registro de empresa y creador, inicio de sesión y recuperación |
| US-12–US-14 | Perfil empresarial con versiones, perfil del creador y vinculación de redes sociales |
| US-15–US-16 | Campañas propias, edición de borradores, requisitos, entregables, compensación y publicación |
| US-17–US-19 | Búsqueda con filtros y paginación, detalle, envío, edición y cancelación de postulaciones |
| US-20–US-21 | Evaluación de postulantes, selección/rechazo y aceptación bilateral de acuerdos |
| US-22–US-25 | Colaboraciones, entrega y correcciones, revisión, incidencias, resoluciones e historial |
| US-26–US-28 | Vinculación PayPal Sandbox, planes, suscripción, compensaciones e historial financiero |
| US-29–US-30 | Métricas con fuente y periodo, evidencia manual, revisión, atribución e interacciones |

El formulario de contacto de demostración se retiró siguiendo el cambio de Kotlin.

Desde **Inicio**, las empresas abren **Pagos y suscripción** y los creadores abren **Cuenta receptora**. Los enlaces de aprobación solo admiten PayPal Sandbox. Al volver del navegador se consulta el estado del recurso al servidor. La aprobación del navegador y el ingreso de fondos tienen estados independientes del envío de la compensación al creador.

Desde **Colaborar → Detalle de colaboración → Ver resultados**, ambos roles consultan métricas y atribución. El creador registra evidencia y la empresa la revisa y gestiona enlaces y códigos. Los registros de demostración se identifican en las pantallas y sus totales se muestran por separado.

## Estructura

Los contextos `identity`, `campaign`, `collaboration`, `billing` y `performance` están en `lib/features`. La organización por funcionalidades toma como referencia [EasyMovie Flutter](https://github.com/upc-pre-202620-1acc0238-4950/easymovie-mobile-flutter).

- `domain` define entidades, reglas y contratos de repositorio.
- `application` coordina los casos de uso y las validaciones de cada contexto.
- `infrastructure` implementa adaptadores REST, mapeadores y almacenamiento seguro.
- `presentation` contiene pantallas, formularios y ViewModels con `ChangeNotifier`.
- `lib/app` reúne las dependencias por constructor, la navegación por rol y la composición de los contextos.
- `lib/core` concentra errores, cliente HTTP, archivos privados y componentes compartidos.

La sesión JWT y los borradores se guardan mediante `flutter_secure_storage`. Al reiniciar se verifica la cuenta con `GET accounts/me`. Cerrar sesión elimina la credencial y el historial privado de navegación. Los borradores anteriores siguen siendo legibles. Las ediciones de campañas, perfiles y postulaciones envían la versión esperada para detectar cambios concurrentes.

## Dependencias y versiones

Se conservan estas restricciones en `pubspec.yaml` y en la sección `sdks` de `pubspec.lock`.

```yaml
environment:
  sdk: '>=3.14.0 <4.0.0'
  flutter: '>=3.50.0'
```

Las versiones de los paquetes existentes se mantienen. Se agregó `file_selector: 1.0.4` para seleccionar adjuntos. `http_parser: 4.1.2` y `path_provider: 2.1.6`, que ya estaban en el lockfile como dependencias transitivas, ahora son directas para enviar el tipo MIME y guardar archivos privados. El lockfile está incluido para reproducir la resolución.

## Ejecutar

Requiere Flutter 3.50 o superior con Dart compatible con el rango declarado. La compilación de depuración usa el backend de Azure en `http://40.75.23.68:8081/api/v1/`. Puedes consultar [Swagger de CollabPro](http://40.75.23.68:8081/swagger-ui/index.html).

```powershell
flutter pub get
flutter devices
flutter run
```

El tipo de cuenta se elige al registrarse. El registro exitoso lleva al inicio de sesión. Las cuentas y credenciales de demostración están documentadas en el README de `platform` del proyecto original.

Instagram y TikTok requieren credenciales de proveedor configuradas en el servidor. PayPal requiere su configuración Sandbox y cuentas de prueba. Los correos de recuperación del backend local se capturan en Mailpit.

### Simulador de iOS

Desde macOS con Xcode y un simulador iniciado, ejecuta:

```bash
flutter pub get
flutter devices
flutter run -d <id-del-simulador>
```

El proyecto incluye el esquema `collabpro://` para recuperación, autorización social y retornos de PayPal. Los entitlements de Keychain se configuran en los tres modos de compilación. `Info-Debug.plist` permite el endpoint HTTP de Azure durante depuración. Las compilaciones de distribución requieren configurar una API HTTPS.

Los archivos descargados en iOS se guardan en Documentos de CollabPro y pueden consultarse desde la app Archivos. La compilación y ejecución con Xcode requieren comprobación en macOS.

### Android y distribución

```powershell
flutter build apk --debug
flutter build apk --dart-define=API_BASE_URL=https://tu-dominio/api/v1/
```

### Backend local

En la carpeta `platform` del proyecto original, ejecuta `docker compose up --build -d`. Desde Flutter, para el emulador Android:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8081/api/v1/
```

En el simulador de iOS usa `http://localhost:8081/api/v1/`. En un teléfono físico usa la IP del equipo que aloja el backend. Mailpit local está disponible en `http://localhost:8025`.

## Vista web y validación

La vista web usa `/api/v1/` bajo el mismo origen. Para conectar con Azure se puede servir mediante un proxy local:

```powershell
flutter build web --debug
npx --yes http-server build/web -a 127.0.0.1 -p 8767 -c-1 -P http://40.75.23.68:8081
```

Abre [CollabPro web](http://127.0.0.1:8767/). Los retornos con esquema de la aplicación se comprueban en la app móvil.

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

Las pruebas cubren navegación de sesión, contratos de escritura con versiones, lectura de borradores anteriores y validación de retornos PayPal. La comprobación de lectura contra Azure cubre los repositorios de los cinco contextos. El consentimiento con cuentas sociales reales, las aprobaciones y los pagos en PayPal Sandbox requieren pruebas con cuentas del proveedor.
