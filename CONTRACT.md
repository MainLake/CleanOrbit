# Normas de CleanOrbit

Estas normas de producto, seguridad y arquitectura se aplican a todo el código. Un pull request que no las cumpla no se puede aceptar.

## Producto

CleanOrbit es una app nativa de macOS, gratuita y de código abierto, para recuperar espacio en el disco. Está pensada sobre todo para Macs de 256 o 512 GB.

- No tiene suscripciones ni funciones de pago.
- Solo se ejecuta cuando el usuario la abre. No instala procesos en segundo plano.
- La única conexión a internet es la consulta de versiones nuevas en GitHub al abrirse. Se puede desactivar y no envía datos del usuario.
- Está escrita para personas sin conocimientos técnicos. Cada elemento dice qué es, de qué app viene y qué pasa al borrarlo. Una ruta del sistema no basta como explicación.

## Seguridad de los archivos

### Niveles

Cada elemento tiene un `SafetyLevel`:

- `safeAuto`: se vuelve a crear solo y borrarlo no hace perder sesiones, contraseñas ni documentos. Sale marcado en Limpieza rápida.
- `reviewRequired`: puede que sobre, pero lo decide el usuario. Sale sin marcar.
- `protected`: sistema operativo, llaveros, documentos, fotos, sesiones y ajustes importantes. `SystemPathGuard` impide borrarlo.

### Excepciones

Las reglas de limpieza solo tienen una excepción dentro de Documentos: las carpetas que un proyecto de código puede regenerar (`node_modules`, `.next`, `.build`, `target`). Al lado tiene que estar el archivo que permite recrearlas, y siempre son `reviewRequired`.

Las demás excepciones exigen que el usuario elija un elemento y lo confirme. Las reglas de limpieza no pueden usarlas:

- Archivos personales sueltos (`validatePersonalFileRemoval`). Se envían a la Papelera de uno en uno. No se aceptan carpetas, enlaces, `~/Library` ni el interior de paquetes, como fototecas o proyectos. CleanOrbit nunca los marca ni los propone en grupo.
- Mapa del disco (`manualRemoval`). Permite enviar a la Papelera un elemento de la carpeta personal o la carpeta oculta de una herramienta. Por defecto, todo lo que hay en la carpeta personal se trata como del usuario, también en Descargas y en las carpetas que él ha creado: antes de quitarlo se avisa de que no se vuelve a crear. Solo van sin ese aviso lo que un proyecto de código puede regenerar, lo que se puede limpiar en `~/Library`, las cachés ocultas permitidas (`.cache`, `.npm/_cacache`) y las apps de `~/Applications` y `/Applications`. Las carpetas ocultas de herramientas tienen su propio aviso. Siguen bloqueadas las carpetas principales (Documentos, Escritorio, Imágenes, Películas, Música, Descargas, Aplicaciones y Biblioteca), las credenciales (`.ssh`, `.gnupg`, `.aws`…), los archivos ocultos sueltos de la carpeta personal y los datos internos de `~/Library`. Dentro de Documentos, Escritorio, Imágenes, Películas y Música también se bloquean los elementos ocultos. Las fototecas y el interior de los paquetes están bloqueados en toda la carpeta personal.
- Programas de terminal. Solo se ofrecen si un comando de `~/.local/bin` o `~/bin`, o un arranque de `~/Library/LaunchAgents`, apunta a su carpeta y a ninguna otra. Antes de moverlos se comprueban otra vez y se detienen; si siguen en marcha, no se mueve nada. Los archivos de la terminal (`.zshrc`, `.zprofile`…) no se modifican, solo se informa.

### Borrado

- Los archivos van a la Papelera. Borrarlos para siempre necesita otra confirmación.
- No se borran los cachés de una app abierta sin avisar o permitir omitirla. El mapa no quita una app abierta ni sus cachés.
- «Liberar» borra solo lo que envió a la Papelera esa misma limpieza o ese recorrido, nunca lo de otras pantallas.
- Desinstalar una copia de una app no se lleva los datos que usa otra copia instalada.
- Los tamaños son los que cada archivo ocupa de verdad en el disco. Los archivos de iCloud que no están descargados no cuentan.
- Toda limpieza se puede simular sin modificar el disco.

## Arquitectura

El proyecto sigue Clean Architecture. Cada capa es un módulo de Swift Package Manager, así que el compilador impide las dependencias que no corresponden:

- `OrbitDomain`: entidades, casos de uso y protocolos como `ScannerRule`, `PathSafetyValidator` y `TrashService`. No depende de la interfaz ni accede al disco.
- `OrbitInfrastructure`: análisis del disco, `SystemPathGuard`, Papelera, detección de apps abiertas y reglas de limpieza.
- `OrbitUI`: componentes, vistas de SwiftUI y ViewModels con `@Observable`.
- `CleanOrbitApp`: punto de entrada. `AppCompositionRoot` crea las dependencias y las conecta.

### Lo que no se acepta

- Archivos de más de unas 180 líneas o ViewModels que lo hacen todo.
- *Singletons* globales que cambian de estado.
- Trabajo de disco en el `MainActor`.
- `try!`, `as!` o desempaquetado forzado en el código de la app.
- Pruebas que toquen carpetas reales del usuario. Usa directorios temporales o dobles de prueba.
