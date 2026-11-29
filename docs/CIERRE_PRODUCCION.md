# Cierre antes de producción (Fase 6)

Producción es otra cuenta, con el código original. **Nada de esto se aplica
ahí hasta que cada punto esté probado en staging.**

## Ya resuelto en código
- La URL del backend y la llave de MapTiler viven en `lib/config/app_config.dart`.
- Por defecto la app apunta a STAGING. Para otro destino se compila con
  `--dart-define`, sin tocar código:

```powershell
flutter build apk --release `
  --dart-define=API_BASE_URL=https://TU-BACKEND/api `
  --dart-define=MAPTILER_KEY=TU_LLAVE_NUEVA
```

## Pendiente, requiere una decisión o acción tuya
| # | Tema | Qué hacer | Riesgo si se omite |
|---|------|-----------|--------------------|
| 1 | Llave de MapTiler | Crear una llave nueva en MapTiler, restringirla (apps/orígenes) y pasarla con `--dart-define`. Luego quitar la llave vieja del `defaultValue` y revocarla. | La llave actual está en un repositorio público. |
| 2 | Identificador del paquete | Hoy es `com.example.matchdeportivo_app`. Cambiarlo exige registrar la app nueva en Firebase y reemplazar `google-services.json`, o se rompen las notificaciones. | Google Play no acepta `com.example`. |
| 3 | Firma de la app | El release usa la llave de debug. Crear un keystore propio, guardarlo fuera del repo (`*.keystore` ya está ignorado) y configurar `key.properties`. | No se puede publicar ni actualizar la app. |
| 4 | Repositorios | Pasar front y back a privados cuando termines de rotar llaves. El historial de git conserva lo anterior. | Código y llaves antiguas visibles. |
| 5 | Dependencias | 39 paquetes tienen versiones nuevas (flutter_map, geolocator, flutter_secure_storage, firebase). Actualizar en una rama aparte con pruebas. | Avisos de Gradle/Kotlin hoy; fallos futuros. |
| 6 | Backend | Fusionar PR #10 y #11, correr `sincronizar_premium --diagnostico`, mantener `PREMIUM_SYNC_ENABLED=False` hasta verificar. | Estados Premium inconsistentes. |

## Antes de publicar
- APK de staging probado en teléfono real (GPS, mapa, Premium, chat).
- `flutter analyze` sin errores y tests en verde.
- Plan de vuelta atrás: cada fase es un commit revertible.
