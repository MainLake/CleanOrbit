# Contrato Fundacional del Proyecto — CleanOrbit

> Este documento define las reglas no negociables de producto, experiencia de usuario, seguridad y arquitectura de software de **CleanOrbit**. Todo pull request o nuevo módulo debe respetar este contrato.

---

## 1. Visión y Propósito

**CleanOrbit** es una aplicación nativa para macOS, **100% gratuita y Open Source**, diseñada para recuperar almacenamiento y mantener el sistema limpio de forma intuitiva, rápida y segura — especialmente en equipos con almacenamiento limitado (256 GB / 512 GB).

### Principios frente a alternativas comerciales (como CleanMyMac)
1. **Cero suscripciones ni muros de pago.**
2. **Cero *bloatware* ni procesos ocultos:** CleanOrbit solo se ejecuta cuando el usuario la abre. No instala *daemons* residentes innecesarios que consuman RAM o batería.
3. **Transparencia radical para personas no técnicas:** Ningún elemento se muestra únicamente como una ruta críptica de sistema. Todo hallazgo explica en lenguaje humano qué es, a qué aplicación pertenece y qué pasa si se limpia.

---

## 2. Garantías de Seguridad (*Zero-Brick Contract*)

1. **Clasificación estricta (`SafetyLevel`):**
   - `safeAuto` (Verde): Archivos 100% regenerables sin pérdida de sesiones, contraseñas ni documentos. Seleccionados por defecto en *Smart Clean*.
   - `reviewRequired` (Ámbar): Archivos potencialmente prescindibles que requieren confirmación explícita del usuario (desmarcados por defecto).
   - `protected` (Bloqueado): Rutas del sistema operativo, SIP, llaveros (`Keychains`), documentos personales, fotos, cookies/sesiones activas y configuraciones críticas. Protegidas de forma inmutable por `SystemPathGuard`.
2. **Papelera primero (*Trash-First Policy*):** Por defecto, los archivos se envían a la Papelera de macOS para permitir recuperación inmediata ante cualquier duda.
3. **Respeto a aplicaciones abiertas:** Nunca borrar cachés activos de una aplicación en ejecución sin advertir o permitir omitirla.
4. **Precisión en APFS e iCloud:** Medir siempre el tamaño físico real asignado en disco (`totalFileAllocatedSizeKey`) e ignorar archivos desalojados en la nube de iCloud Drive que no ocupan espacio local.
5. **Modo Simulación (*Dry Run*):** Toda operación de limpieza soporta ejecución simulada sin modificar el disco.

---

## 3. Clean Architecture y Reglas de Código

El proyecto aplica **Clean Architecture** estricta verificada por el compilador mediante módulos separados en Swift Package Manager:

- **`OrbitDomain`**: Entidades inmutables, casos de uso y protocolos (`ScannerRule`, `PathSafetyValidator`, `FileSystemGateway`, `TrashService`, `RunningAppsProvider`). Cero dependencias de UI o acceso directo a disco.
- **`OrbitInfrastructure`**: Motor asíncrono APFS, `SystemPathGuard`, integración con Papelera nativa (`FileManager.trashItem`), detector de apps activas (`NSRunningApplication`) y catálogo modular de reglas de detección.
- **`OrbitUI`**: Sistema de diseño reutilizable, vistas SwiftUI declarativas y ViewModels ligeros con `@Observable`.
- **`CleanOrbitApp`**: Punto de entrada (`CompositionRoot`) donde se ensamblan e inyectan las dependencias explícitamente.

### Antipatrones Prohibidos
- Prohibidos los *God ViewModels* o vistas mayores a ~180 líneas.
- Prohibidos los *singletons* mutables globales ocultos.
- Prohibido bloquear el `MainActor` con operaciones de disco.
- Prohibido usar `try!` / `as!` / *force unwraps* en código de producción.
- Prohibido ejecutar pruebas unitarias contra carpetas reales del usuario; todo test debe operar sobre directorios temporales aislados o dobles de prueba.
