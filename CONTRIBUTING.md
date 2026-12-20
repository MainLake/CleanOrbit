# Cómo contribuir a CleanOrbit

Antes de empezar, lee [`CONTRACT.md`](./CONTRACT.md), sobre todo la sección «Seguridad de los archivos».

## Añadir una regla de limpieza (`ScannerRule`)

Una regla nueva no necesita cambios en la interfaz ni en el motor de limpieza.

1. Crea una estructura `Sendable` en `Sources/OrbitInfrastructure/Rules/` que implemente el protocolo `ScannerRule` de `OrbitDomain`.
2. Escribe las descripciones para alguien sin conocimientos técnicos. Di qué es la carpeta o el archivo y qué pasa al borrarlo, por ejemplo: "La app volverá a descargar miniaturas al abrirse; tu cuenta seguirá iniciada".
3. Elige el `SafetyLevel`. Usa `.safeAuto` solo si el archivo se vuelve a crear y borrarlo no hace perder trabajo, sesiones ni licencias. En caso de duda, usa `.reviewRequired`.
4. Registra la regla en `DefaultRulesCatalog.swift`.
5. Añade pruebas en `Tests/OrbitInfrastructureTests/` con un directorio temporal aislado (`FileManager.default.temporaryDirectory`). Son obligatorias y deben comprobar qué archivos se detectan y cuáles no se deben tocar.

## Textos y traducciones

Los textos se escriben en español en el código y ese texto es la clave de la traducción. SwiftUI traduce los literales de `Text`, `Button` o `Label`. Si guardas el texto en un `String`, usa `String(localized: "…")`.

Escribe frases completas. No las armes uniendo trozos, porque el orden cambia en cada idioma.

Las traducciones están en `Resources/Localizable.xcstrings`, que se puede editar con Xcode. Después de añadir o cambiar un texto:

1. Ejecuta `./Scripts/update-strings.sh` para pasar los textos del código al catálogo.
2. Traduce los textos nuevos a todos los idiomas y borra los que aparezcan como `stale`.
3. Ejecuta `swift test`. `TranslationCatalogTests` falla si falta una traducción o si no coinciden los huecos como `%@`.

Para añadir un idioma, agrégalo al catálogo, a `CFBundleLocalizations` en `Resources/Info.plist`, a `AppLanguage` y a la lista de `TranslationCatalogTests`.

## Comandos

```bash
# Compilar
swift build

# Ejecutar las pruebas
swift test

# Crear CleanOrbit.app
./Scripts/build-app.sh
```

## Crear el instalador

```bash
./Scripts/make-dmg.sh
```

Crea `dist/CleanOrbit-<versión>.dmg`, para Apple Silicon e Intel, y su suma SHA-256. La versión sale de `Resources/Info.plist`.

Sin una firma de Developer ID, quien descargue la app tendrá que autorizarla en Ajustes del Sistema > Privacidad y seguridad. Para evitarlo, guarda una vez tus datos de Apple con `xcrun notarytool store-credentials cleanorbit` y después ejecuta:

```bash
CODESIGN_IDENTITY="Developer ID Application: Nombre (EQUIPO)" NOTARY_PROFILE=cleanorbit ./Scripts/make-dmg.sh
```
