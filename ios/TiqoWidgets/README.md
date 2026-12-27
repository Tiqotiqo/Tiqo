# Extensión de iPhone: isla dinámica y widgets

El código está hecho, pero el *target* se añade desde Xcode (necesita tu equipo de firma). Son cinco minutos:

1. Abre `ios/Runner.xcworkspace`. **File › New › Target › Widget Extension**. Nombre `TiqoWidgets`, sin «Configuration App Intent». Identificador: `app.inlitx.tiqo.TiqoWidgets`. Versión mínima: iOS 16.2.
2. Borra los `.swift` que crea Xcode y añade a ese target los de esta carpeta (`TiqoWidgets.swift`, `TiqoLiveView.swift`, `es.lproj/Localizable.strings`, `PrivacyInfo.xcprivacy`). Como Info.plist, el de aquí.
3. `ios/Shared/TiqoLiveActivity.swift` ya está en `Runner`: márcalo también en `TiqoWidgets` (File inspector › Target Membership).
4. En **Signing & Capabilities** elige tu equipo en los dos targets. `Runner` ya trae su grupo compartido (`Runner/Runner.entitlements`); en `TiqoWidgets`, pon `TiqoWidgets/TiqoWidgets.entitlements` en **Build Settings › Code Signing Entitlements** y comprueba que sale `group.app.inlitx.tiqo` en **App Groups**.
5. En **Build Phases** de `Runner`, sube «Embed Foundation Extensions» por encima de «Thin Binary». Si no, Xcode se queja de un ciclo.

Con eso funcionan la isla dinámica y los widgets de inicio: `lib/mobile/m_widgets.dart` ya les pasa los datos por ese grupo.
