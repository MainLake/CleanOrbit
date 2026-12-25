# CleanOrbit

[English](./README.en.md)

CleanOrbit es un limpiador de almacenamiento para macOS, gratuito y de código abierto. Muestra qué ocupa espacio en el disco, explica para qué sirve cada cosa y ayuda a borrar lo que sobra. Está pensado sobre todo para Macs de 256 o 512 GB. No tiene suscripción ni telemetría, y no deja procesos en segundo plano.

Su única conexión a internet es para avisarte de las versiones nuevas: al abrirse, consulta la lista de versiones en GitHub. No envía ningún dato tuyo, aunque GitHub ve tu dirección IP, como cualquier página que visitas. No descarga ni instala nada, y puedes desactivar la consulta en los Ajustes de CleanOrbit (⌘,).

## Descargar

La versión 1.0.0-beta.1 es una beta: funciona, pero la han probado pocas personas y puede tener fallos. Ten una copia de seguridad y revisa la lista antes de limpiar.

1. Descarga `CleanOrbit-1.0.0-beta.1.dmg` desde [Releases](https://github.com/MainLake/CleanOrbit/releases).
2. Ábrelo y arrastra CleanOrbit a Applications.
3. Abre la app y sigue la bienvenida para dar el Acceso total al disco. Sin ese permiso, macOS oculta algunas carpetas.

Necesita macOS 14 (Sonoma) o posterior y funciona en Macs con Apple Silicon o Intel. La app está firmada y notarizada por Apple.

Si algo falla, [cuéntalo aquí](https://github.com/MainLake/CleanOrbit/issues/new/choose).

## Qué hace

- Limpieza rápida busca archivos que las apps vuelven a crear: cachés, registros antiguos e informes de fallos. También muestra lo que hay en la Papelera.
- Limpieza profunda añade navegadores (sin cerrar sesiones), instaladores y archivos olvidados en Descargas, y cachés y proyectos de programación.
- Recupera espacio usa ese mismo análisis y pregunta por un grupo de archivos en cada paso, del que más ocupa al que menos. Al final compara el espacio libre de antes y de ahora.
- Mapa del disco enseña cuánto ocupa cada carpeta y permite enviar a la Papelera lo que elijas, de uno en uno.
- Aplicaciones desinstala apps, con sus datos o sin ellos, quita programas de terminal con sus comandos y su arranque automático, y encuentra restos de las apps que ya borraste.
- Historial guarda cada limpieza en tu Mac y permite devolver los archivos a su sitio mientras sigan en la Papelera.

La primera vez que se abre, una bienvenida de tres pantallas explica cómo funciona y cómo dar el Acceso total al disco. Se puede volver a ver desde el menú Ayuda.

## Qué pasa con los archivos

Lo que limpias va a la Papelera. Para borrarlo del todo hay que confirmarlo aparte. Las fotos, los videos y los documentos no vienen marcados, y el modo simulación calcula el resultado sin mover archivos.

`SystemPathGuard` bloquea macOS, las contraseñas y los datos internos de las apps antes de cualquier borrado. Tus documentos solo se pueden quitar de uno en uno y con confirmación. CleanOrbit tampoco limpia los datos de una app abierta ni los archivos de iCloud que no están descargados. Los tamaños se calculan con los bloques que cada archivo ocupa en APFS.

## Idiomas

La app está en español, inglés, portugués de Brasil, francés, alemán e italiano. Usa el idioma del Mac; para elegir otro, abre los Ajustes de CleanOrbit (⌘,).

Si encuentras una traducción que suena mal, en [`CONTRIBUTING.md`](./CONTRIBUTING.md) se explica cómo corregirla.

## Compilar

Necesitas macOS 14 (Sonoma) o posterior y Xcode 16 o posterior, con Swift 6.

```bash
# Ejecutar las pruebas
swift test

# Abrir el proyecto en Xcode
open Package.swift

# Crear ./build/CleanOrbit.app
./Scripts/build-app.sh
```

Si abres el proyecto en Xcode, la app sale siempre en español, porque las traducciones se añaden al crear `CleanOrbit.app` con el script. El Acceso total al disco se pierde cada vez que compilas sin un certificado de firma; hay que volver a darlo.

## Código

Está escrito en Swift 6 con concurrencia estricta y SwiftUI, sin dependencias externas. Se divide en cuatro módulos: `OrbitDomain` (reglas del negocio), `OrbitInfrastructure` (disco y sistema), `OrbitUI` (interfaz) y `CleanOrbitApp`, que une los otros tres.

Las normas de arquitectura y seguridad están en [`CONTRACT.md`](./CONTRACT.md). Para añadir una regla de limpieza, consulta [`CONTRIBUTING.md`](./CONTRIBUTING.md).

## Licencia

[MIT](./LICENSE)
