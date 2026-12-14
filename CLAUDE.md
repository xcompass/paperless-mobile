# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

### Setup
```bash
# Install all dependencies and run code generation
bash scripts/install_dependencies.sh
# Equivalent steps manually:
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
```

### Code generation
```bash
# Regenerate all generated files (.g.dart, .freezed.dart, routes)
dart run build_runner build --delete-conflicting-outputs

# Localization only
flutter gen-l10n

# API models from OpenAPI spec
bash scripts/generate_models.sh
```

### Running & building
```bash
flutter run
flutter build apk --split-per-abi
```

### Testing
```bash
flutter test                              # all unit/widget tests
flutter test test/src/bloc/              # specific directory
flutter test integration_test/           # integration tests (requires device/emulator)
flutter test --coverage                  # with lcov.info output
```

### Linting & formatting
```bash
dart format .
dart analyze
```

### Git hooks
```bash
bash scripts/install_git_hooks.sh        # installs hooks/pre-commit (format + analyze)
```

## Architecture

### Entry point & DI
`lib/main.dart` wires everything together: `MultiProvider` for dependency injection (API clients, services, Cubits), `HydratedBloc` storage initialization, GoRouter setup, and the top-level `MaterialApp.router`.

### State management (three layers)

1. **`HydratedCubit` via `LocalStore`** (`lib/core/store/local_store.dart`) — persists to disk. Stores all cross-session app state in slices: `GlobalSettings` (locale, color scheme), `LocalUserAppState` (per-user UI state), `UserCredentials`, document filters. Access anywhere via `context.localStore`.

2. **`CachedQuery` / `CachedQueryFlutter`** (`lib/core/repository/`) — handles all server data. Repositories use `InfiniteQuery` for paginated lists and `Mutation` for write operations. Configured with `refetchOnConnection` and `refetchOnResume`. Do not duplicate server state into Cubits.

3. **Feature Cubits** (`lib/features/*/cubit/`) — short-lived state for UI flows (authentication steps, scanner, upload progress, etc.).

### Routing
Type-safe GoRouter. Each route file in `lib/routing/routes/` uses `@TypedGoRoute` annotations and generates `.g.dart` companion classes via `go_router_builder`. Shell routes handle authenticated vs unauthenticated scaffold layouts. Always use the generated typed route classes (e.g., `DocumentsRoute().go(context)`), not string paths.

### API layer
`lib/api/modules/` contains abstract interface + Dio-based implementations for each Paperless-ngx API domain (documents, labels, tasks, etc.). All HTTP is done through the `SessionManager` (`lib/core/security/`), which owns the Dio client and handles client certificates, custom headers, and TLS. Repositories (`lib/core/repository/`) wrap the API modules and add caching.

### Multi-account support
Users are identified by a hashed `userId` (email + server URL). `LocalStore` tracks `loggedInAppUserId` and a per-user `LocalUserData` map. Account switching calls `setLoggedInAppUserId()`. Credentials are stored per-user in `flutter_secure_storage`.

### Feature module structure
Each feature under `lib/features/` follows:
```
feature_name/
├── cubit/          # State management for this feature
├── model/          # Feature-specific domain models
├── view/
│   ├── pages/      # Full screens
│   └── widgets/    # Reusable widgets scoped to this feature
└── services/       # Feature-specific services (if needed)
```

### Localization
ARB source files in `lib/l10n/`. Generated `S` class in `lib/generated/l10n/`. Access via `S.of(context)!.someKey`. After editing any `.arb` file run `flutter gen-l10n`.

### Document scanning
The in-app scanner in `lib/features/scanner/` (`PaperlessMobileDocumentScanner`, edge detection via `opencv_dart`) drives the camera UI. `scanner_page.dart` creates a `DocumentScan` draft through `DocumentScannerCubit.createDocumentScan()`, pushes the scanner, then persists or discards the draft; `DocumentScannerCubit.initialize()` restores saved scans across restarts.

Fork-only: Settings → Behavior → Document scanner (`GlobalSettings.scannerEngine`) chooses between `cunning_document_scanner` (ML Kit on Android, VisionKit on iOS; the default) and the OpenCV scanner. `lib/features/document_scan/services/cunning_scan_import.dart` copies cunning's images into the draft's `original/` and `edited/` directories as full-image pages; `scanner_page.dart` only branches on the setting at the top of `_openDocumentScanner` (new scan). A draft's Edit button (`_openExistingDocumentScanner`) always opens upstream's editor, since that is the only place to re-crop, delete or reorder pages. While a cunning scan runs, `startCunningScan` covers the app with a progress overlay (`view/widgets/cunning_scan_progress.dart`) and ignores further taps (`cunningScanInProgress`).

### Code generation targets
| Annotation | Generator | Output |
|---|---|---|
| `@JsonSerializable` | `json_serializable` | `.g.dart` (DTOs) |
| `@freezed` | `freezed` | `.freezed.dart` (immutable classes) |
| `@CopyWith` | `copy_with_extension` | `.g.dart` |
| `@TypedGoRoute` | `go_router_builder` | `.g.dart` (route classes) |
| `@GenerateMocks` | `mockito` | `.mocks.dart` (test mocks) |
| `@HiveType` | `hive_ce_generator` | `.g.dart` (Hive adapters) |

Never edit `.g.dart` or `.freezed.dart` files manually.

### build.yaml notes
`json_serializable` is configured with `field_rename: snake` and `explicit_to_json: true` globally. Mockito mock generation covers both `lib/` and `test/` trees.
