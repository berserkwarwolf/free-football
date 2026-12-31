# APK Android

El proyecto usa Godot 4.8 estable y GDScript. No requiere complementos, servicios en línea ni compras.
El APK universal contiene bibliotecas para ARM32, ARM64 y x86_64. El dispositivo requiere Android y una GPU compatible con el renderizador de compatibilidad de Godot (OpenGL ES 3.0).

## GitHub Actions

Cada cambio del juego en main activa el workflow **Android APK**. También admite "Run workflow" manual:

1. Descarga Godot 4.8 y sus plantillas oficiales; compara sus sumas SHA-512.
2. Importa el proyecto y ejecuta todas las pruebas `tests/test_*.gd` y el arranque headless.
3. Exporta y firma un APK de desarrollo; comprueba la firma, ID de paquete y arquitecturas.
4. Guarda el APK y su SHA-256 en el artifact del run.
5. Instala ese mismo APK en un emulador Android 35 x86_64, corta datos y Wi-Fi, abre el juego, comienza un partido, ejecuta un trazo y comprueba que no haya errores fatales o de shaders, y que la captura de pantalla contenga el césped y marcador visibles.
6. Solo si todo lo anterior pasa, publica un Release con etiqueta única y lo marca como último.

- APK: [último Release](https://github.com/berserkwarwolf/free-football/releases/latest).
- Diagnóstico: [Actions](https://github.com/berserkwarwolf/free-football/actions). Incluso si falla el emulador, el artifact firmado queda disponible cuando el export se completó correctamente. Eso no equivale a una prueba Android aprobada.

## Firma y actualizaciones

La firma inicial es de desarrollo, no para Play Store. Sin configuración adicional, cada compilación genera una clave temporal distinta, que nunca se publica. Android no admite actualizar una aplicación con el mismo package ID firmada por una clave distinta; en ese caso, el APK necesita una instalación nueva. Desinstalar puede borrar las preferencias locales.

Para conservar la identidad de firma, configure una única clave en los **Secrets** de Actions (no en el repositorio ni en una caché pública):

- `FREE_FOOTBALL_KEYSTORE_B64`: keystore en Base64.
- `FREE_FOOTBALL_KEY_ALIAS`: alias de la clave.
- `FREE_FOOTBALL_KEY_PASSWORD`: contraseña del keystore y de la clave (deben coincidir para este método).

Genere y guarde esa clave en un lugar privado, fuera del repositorio. Ejemplo local con Java 17 (el comando pide la contraseña por terminal y no la guarda en el historial):

```sh
keytool -genkeypair -alias freefootball -keyalg RSA -keysize 2048 \
  -validity 10000 -storetype PKCS12 -keystore freefootball-private.p12
```

Cargue el Base64 y las credenciales únicamente desde Settings → Secrets and variables → Actions de GitHub. No adjunte el keystore al repositorio, releases, artifacts ni conversaciones.

## Compilación local

Instale Godot 4.8 estable, sus plantillas de exportación correspondientes, Java 17 y el Android SDK según la [documentación oficial](https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_android.html). El script usa Build Tools 36.1.0. Defina `JAVA_HOME` y `ANDROID_SDK_ROOT` (o `ANDROID_HOME`) y ejecute desde la raíz del proyecto:

```sh
GODOT=godot bash ci/run-tests.sh
GODOT=godot bash ci/export-android.sh
```

El proceso genera `build/Free-Football.apk`, `build/Free-Football.apk.sha256` y archivos de evidencia.

Para la prueba automatizada del APK local se necesita además un emulador Android 35 Google APIs x86_64, KVM y ADB. El script usa Mesa Lavapipe por defecto; se puede configurar FF_EMULATOR_GPU para probar otro backend. El script de emulador crea una instancia de prueba, no borra ni instala nada en un teléfono personal. Ejecútelo solo con ningún teléfono conectado y ningún otro emulador activo:

```sh
bash ci/android-smoke.sh
```

El APK es de instalación manual, no una publicación en Google Play. El flujo de producción para Google Play requiere firma y AAB de release, además de los pasos de titularidad y revisión de la tienda.
