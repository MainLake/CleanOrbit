# Guía de Contribución a CleanOrbit

¡Gracias por tu interés en mejorar **CleanOrbit**! Este proyecto está diseñado para que cualquier desarrollador pueda agregar nuevas reglas de limpieza o mejoras visuales sin romper la arquitectura ni poner en riesgo los datos de los usuarios.

## Cómo agregar una nueva regla de limpieza (`ScannerRule`)

Gracias a nuestra **Clean Architecture**, añadir soporte para detectar basura de una nueva aplicación o categoría **no requiere modificar la interfaz gráfica ni el motor central**:

1. **Lee primero [`CONTRACT.md`](./CONTRACT.md)**, en especial la sección *Zero-Brick Contract*.
2. Crea una estructura `Sendable` dentro de `Sources/OrbitInfrastructure/Rules/` que implemente el protocolo `ScannerRule` de `OrbitDomain`.
3. Define descripciones **en lenguaje humano y amigable** (pensando en usuarios no técnicos):
   - Qué es esa carpeta/archivo.
   - Qué efecto secundario tiene borrarlo (ej. *"La app volverá a descargar miniaturas al abrirse; tu cuenta seguirá iniciada"*).
4. Elige el `SafetyLevel` correcto:
   - Usa `.safeAuto` **únicamente** si el archivo es 100% regenerable y jamás provoca pérdida de trabajo, sesiones o licencias.
   - Ante cualquier duda, usa `.reviewRequired`.
5. Registra la regla en `DefaultRulesCatalog.swift`.
6. **Obligatorio:** Añade pruebas unitarias en `Tests/OrbitInfrastructureTests/` usando un directorio temporal aislado (`FileManager.default.temporaryDirectory`) que verifiquen tanto los archivos detectados como los archivos que **no** deben tocarse.

## Comandos habituales

```bash
# Compilar todo el proyecto con Swift 6 Strict Concurrency
swift build

# Ejecutar toda la suite de pruebas unitarias
swift test

# Empaquetar la aplicación nativa CleanOrbit.app
./Scripts/build-app.sh
```
