# CleanOrbit 🪐

**Limpieza inteligente, transparente y 100% Open Source para macOS.**

CleanOrbit ayuda a cualquier usuario de Mac — especialmente en equipos con **256 GB o 512 GB** de almacenamiento — a recuperar gigabytes de archivos basura, entender en lenguaje humano qué está ocupando espacio y limpiar su sistema con total seguridad, **sin suscripciones, sin telemetría y sin procesos ocultos en segundo plano**.

---

## ✨ Pilares de CleanOrbit

- **Pensado para humanos, no solo para técnicos:** Traduce rutas oscuras del sistema (`~/Library/Caches`, `DiagnosticReports`, `Application Support`) en explicaciones claras sobre qué hace cada elemento y por qué es seguro limpiarlo.
- **Seguridad *Zero-Brick*:** Guardián central inmutable (`SystemPathGuard`), respeto a aplicaciones abiertas, cálculo exacto de bloques físicos en APFS, exclusión automática de archivos sin descargar en iCloud y envío a la Papelera por defecto (*Trash-First*) con modo **Simulación (*Dry Run*)**.
- **100% Nativo y Ultraligero:** Construido con **Swift 6** (*Strict Concurrency*) y **SwiftUI** moderno (`@Observable`), sin dependencias externas pesadas ni motores web embebidos.
- **Clean Architecture Modular:** Separación estricta en `OrbitDomain`, `OrbitInfrastructure`, `OrbitUI` y `CleanOrbitApp` para facilitar el mantenimiento y las contribuciones de la comunidad.

---

## 🧭 Módulos

1. **Smart Clean (1 Clic):** Escaneo rápido de basura 100% regenerable (cachés seguros de aplicaciones, registros antiguos, reportes de fallos, cachés de navegadores sin cerrar sesiones).
2. **Deep Clean (Cazador de Datos del Sistema):** Inspección guiada de instaladores olvidados (`.dmg`, `.pkg`), datos pesados en `Application Support` y cachés de herramientas avanzadas.
3. **Space Map:** Exploración visual rápida de las carpetas que más almacenamiento físico consumen.
4. **Uninstaller & Leftovers:** Eliminación completa de aplicaciones y búsqueda de residuos huérfanos.

---

## 🚀 Requisitos y Ejecución

- **macOS 14.0 (Sonoma)** o superior.
- **Swift 6.0+** / Xcode 16+.

```bash
# Ejecutar pruebas unitarias
swift test

# Abrir en Xcode directamente
open Package.swift

# Construir el paquete nativo CleanOrbit.app en ./build/CleanOrbit.app
./Scripts/build-app.sh
```

Consulta [`CONTRACT.md`](./CONTRACT.md) para conocer las reglas de arquitectura y seguridad, y [`CONTRIBUTING.md`](./CONTRIBUTING.md) para sumar nuevas reglas de detección.

## 📄 Licencia

Distribuido bajo la licencia [MIT](./LICENSE).
