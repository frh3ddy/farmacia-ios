# Production Polish Epic

**Branch**: `fix/production-polish` (on top of `feature/style-fixes`)
**Asked by Fredy, 2026-12-31**: review every main screen for bugs and rough edges, with an App Store release in mind.

## Done: behavior

- [x] Wi-Fi without internet, DNS failures and a server that can't be reached count as offline, so receipts, counts and adjustments wait and sync. Any successful request sends what was waiting. (0dd0484)
- [x] Producto says when its lots didn't load, instead of "Sin lotes de inventario". It no longer downloads the store's whole aging report (up to 500 products, never shown), which the lots waited for. (8ef67d6)
- [x] The app opens even if the offline store can't; before, it crashed at launch. (fe6be2d)
- [x] A session refresh that answers or fails after someone else signs in changes nothing for them, and two people's refreshes never share an answer.
- [x] The banner says "1 cambio por sincronizar" while a change waits, and "Sincronizando…" only while it's being sent.
- [x] If the offline store can't open, the "Sin conexión" alert no longer promises that changes are saved.
- [x] Inventario reloads when a waiting change is sent. (2b805ef)

## Done: looks and words

- [x] "1 ud" in Ficha rápida, Recibir, the scan summary and Fusionar; "−1 unidad" in Ajustar. An empty month in Gastos says "Aún no hay gastos en diciembre de 2026."; $0.00 por pagar isn't amber. (953ee89)
- [x] Large text: icons stay in their box, the search hint is "Buscar", a code keeps its last digits, and "¿Cómo funciona?" goes below its title. Inicio's amounts line up when there are no sales. (40b3020)
- [x] "2 cambios no se pudieron sincronizar". (2b805ef)

## Done: App Store

- [x] Privacy manifests for the app and the widget, camera text in Spanish, the encryption answer, icons without transparency, no local address in Release. (fe6be2d)
- [x] Errors go to the system log, with their type and code readable in Release; code nobody called is gone. (e5c5a8e)
- [x] `.swiftlint.yml` with bug-type rules only, all passing. `~/dev/toolbox/ios/ios-check` runs it with the tests, both builds and the secrets scan.

## Checked

Every main tab, Más, reports, Producto and Editar in light, dark and the largest text; PIN, Recibir, Contar, Traspasar, Abrir caja and Nuevo producto in light.
Offline in the simulator: server stopped, one adjustment saved ("Sincronizando 1 cambio…"), server started, sent once.

## Open

- [ ] If the offline store can't open, changes queued earlier are hidden without a word (rare).
- [ ] App Store, Fredy: Apple Developer Program, privacy policy and support pages, a demo account for App Review, public or unlisted, and whether the privacy answers are right. The build number goes up with each upload.
- [x] iPhone only, portrait only, for the first release (Fredy, 2026-12-31; branch `fix/iphone-portrait`). iPad and landscape were never designed.
- [ ] VoiceOver: some decorative icons are read aloud; go through each screen with it on.
- [ ] Two compiler warnings (`Answer: Decodable`, InicioViewModel and ResultsViewModel): an error in Swift 6 mode; goes with `swift-6-epic.md`.
- [ ] Large files to split when next touched: CreateProductView, ReceiveInventoryFormView, ProductDetailView, EditProductView, ProductsView, ScanFlowSheet.
- [ ] Reportes: remove "¿Buscas Costo, Margen…?" once everyone knows the new place.
