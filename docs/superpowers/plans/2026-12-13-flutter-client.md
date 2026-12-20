# Flutter client — Implementation Plan

> **Execution status (2026-12-13):** tasks 0–8 implemented in `apps/mobile_flutter` (commits
> `46bd40d`, `1a92170`, plus the model/feedback increment). `flutter analyze` → no issues;
> `flutter test` → 28 passed; release arm64 APK built on `maqsat@desktop-dnugqmp-1`
> (62,633,052 bytes, sha256 `ecdd5acc…d2021`, `artifacts/android/agrovision-flutter-arm64.apk`).
> The model card (`GET /v1/model`) and assessment feedback are in the client now. The server
> mode was also exercised against a live API + worker + KZ bundle (auth → observation → photo →
> assessment → feedback → history), recorded in `VERIFICATION.md`, and on an Android 36 emulator:
> server result 94.5 %, offline TFLite 99.9 % with the network disabled, server and device
> history, model card, feedback. `apps/mobile` was removed after that check. The UI was then
> rebuilt on the Expo visual language (`theme.dart`/`ui.dart`): login, home hero, result,
> history, model, weather and feedback screens; weather coordinates can be entered manually
> when GPS is unavailable. Flutter SDK is installed on Windows (`C:\src\flutter`) so builds and
> tests run locally as well. Camera hardware and GPS remain unverified on a physical phone.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Ship one Flutter Android client with two explicit diagnosis modes (server KZ model, on-device small model), built on Clean Architecture, replacing `apps/mobile`.

**Architecture:** Feature-first Clean Architecture. `domain` holds entities, repository interfaces and use cases and imports no Flutter/http/tflite code; `data` holds DTOs, HTTP/TFLite adapters, file storage and repository implementations; `presentation` holds Riverpod controllers and widgets. A mode-aware repository routes `DiagnoseLeaf` to the server pipeline or the on-device classifier, never silently.

**Tech Stack:** Flutter 3.50.3, Dart 3.14.3, flutter_riverpod, http, flutter_secure_storage, image_picker, image, tflite_flutter, path_provider, intl.

**Spec:** `docs/development/FLUTTER_CLIENT.md`

## Global Constraints

- Flutter 3.50.3 / Dart 3.14.3; `flutter analyze` must be clean; `flutter test` green.
- `lib/features/*/domain/**` must not import `package:flutter`, `dart:io`, `package:http`, `tflite_flutter`.
- No silent mode fallback; every result carries `Provenance`.
- On-device mode never claims "not a plant" (no reject class).
- Model binaries are not in Git; `.gitignore` covers `*.tflite` and `apps/mobile_flutter/assets/models/`.
- API base URL comes from `--dart-define=AGRO_API_URL=...`, default `http://10.0.2.2:8000`.
- UI copy is Russian; disclaimer on every result.

## Review Focus

- A photo larger than 10 MiB or a HEIC file: the app must show a clear error, not a spinner forever.
- Network loss between observation and assessment: the created observation id must be reused on retry (idempotent), not duplicated.
- 401 during polling: session cleared and login shown, draft preserved.
- Low-confidence offline result: wording must not become a diagnosis.
- Missing `.tflite` asset for wheat/sunflower/cucumber in offline mode: explicit "нет локальной модели", not a crash.

---

### Task 0: Scaffold, lint, CI hook

**Files:** `apps/mobile_flutter/pubspec.yaml`, `analysis_options.yaml`, `lib/main.dart`,
`lib/app/*`, empty `core/`+`features/` tree, `apps/mobile_flutter/README.md`,
`.github/workflows/ci.yml` (flutter job), `.gitignore`.

- [x] Create the project on the build server with `flutter create`, copy it into the repo.
- [x] Pin dependencies, set `minSdk 26`, `compileSdk 36`, application id `kz.agrovision`.
- [x] `flutter analyze` and `flutter test` pass on an empty shell.
- [x] Commit `chore: scaffold flutter client`.

### Task 1: Core — Result, Failure, ApiClient

**Files:** `lib/core/error/failure.dart`, `lib/core/error/result.dart`, `lib/core/http/api_client.dart`,
`lib/core/config/app_config.dart`; tests `test/core/*`.

**Interfaces:** `sealed class Failure` (`NetworkFailure`, `UnauthorizedFailure`, `RateLimitedFailure(retryAfter)`,
`ServerFailure(code, message)`, `ValidationFailure(message)`, `ModelMissingFailure(crop)`, `NoRuleFailure`),
`Result<T>` with `fold`, `ApiClient(origin, tokenProvider)` exposing `get`, `postJson`, `postMultipart`,
`delete`, raising `ApiException(status, code, message, retryAfter)`.

- [x] Failing tests with `http.MockClient`: 401 → `UnauthorizedFailure`, 429 → `RateLimitedFailure("12")`,
  500 with code → `ServerFailure`, network error → `NetworkFailure`.
- [x] Implement, run, commit `feat(flutter): add core result and http client`.

### Task 2: Auth

**Files:** `features/auth/domain/*`, `features/auth/data/*`, `features/auth/presentation/*`; tests.

**Interfaces:** `AuthRepository { Future<Session> login(email, password); Future<Session> loginWithToken(token);
Future<void> logout(); Session? cached; }`, `Session { token, expiresIn, account }`, `SignIn` use case,
`authControllerProvider` (`AsyncValue<Session?>`), `LoginScreen`.

- [x] Failing tests: login maps `TokenRead`; invalid credentials → `UnauthorizedFailure`; token kept in memory only.
- [x] Implement, run, commit `feat(flutter): add authentication`.

### Task 3: Catalog

**Files:** `features/catalog/**`, `assets/data/crops.json`, `assets/data/diseases.json`; tests.

**Interfaces:** `Crop { id, nameRu, canAssess, supportStatus, classes }`, `CatalogRepository.catalog()`
(server `/v1/catalog`), `BundledCatalog` from `assets/data/crops.json` for offline crops,
`LabelMapper` (`server: "potato__late_blight" ↔ local: "potato_late_blight"`, aliases `corn→maize`).

- [x] Failing tests: mapping both ways; alias mapping; unsupported crop filtered per mode.
- [x] Implement, run, commit `feat(flutter): add catalog and label mapping`.

### Task 4: Online diagnosis

**Files:** `features/diagnosis/domain/*`, `data/server/*`, `presentation/*`; tests.

**Interfaces:** `DiagnosisRepository.diagnose(LeafPhoto, {cropId}) -> Future<Diagnosis>`,
`Diagnosis { status, candidates, qualityFlags, cropMismatch, advice, provenance, attentionImage }`,
`ServerDiagnosisRepository` (create observation with client UUID → upload photo → create assessment with
`Idempotency-Key` → poll every 1.5 s ×1.4 up to 10 s, 30 attempts), `DiagnoseLeaf` use case.

- [x] Failing tests with a fake `ApiClient`: order of calls; retry reuses observation/photo ids; 401 propagates;
  timeout message.
- [x] Implement, run, commit `feat(flutter): add server diagnosis flow`.

### Task 5: Result & home UI

**Files:** `features/diagnosis/presentation/**`; widget tests.

- [x] Failing widget tests: candidate ordering, disclaimer present, "не удалось распознать" state,
  quality warning text. Implemented in `test/features/result_screen_test.dart` (six tests, fake
  `CatalogController` override, wide test surface so the whole result lays out).
- [x] Implement home (mode switch, crop chips, camera/gallery), result screen, model info screen.
- [x] Run, commit `feat(flutter): add home and result screens`.

### Task 6: History

**Files:** `features/history/**`; tests.

**Interfaces:** `HistoryRepository.page(cursor)`, `delete(id)`, `LocalHistoryStore` (JSON + image files) for
offline mode, `LoadHistory`, `DeleteEntry`.

- [x] Failing tests: pagination cursor, delete removes the file, local store survives a round trip.
- [x] Implement, run, commit `feat(flutter): add history`.

### Task 7: On-device mode

**Files:** `features/diagnosis/data/ondevice/*`, `assets/models/README.txt`; tests.

**Interfaces:** `TfliteDiagnosisRepository` implementing `DiagnosisRepository`,
`TfliteClassifier.load(crop, inputSize)` (assets `assets/models/<crop>.tflite`, labels from the bundled
config), `ModelAssetResolver.available(crop)`; `DiagnosisMode { server, onDevice }` + `settings` repository.

- [x] Failing tests: missing asset → `ModelMissingFailure`; label order maps to configured classes;
  low score → status `uncertain`, never `unrecognized`.
- [x] Implement, run, commit `feat(flutter): add on-device diagnosis mode`.

### Task 8: Weather card

**Files:** `features/weather/**`; tests.

**Interfaces:** `WeatherRepository.risk(lat, lon, cropId)`, `WeatherRisk` entity,
`weatherControllerProvider`, opt-in location via `geolocator` (added here), card on home and result.

- [x] Failing tests: no location → no request; 503 → card hidden; risk level mapping to Russian copy.
- [x] Implement, run, commit `feat(flutter): show weather risk`.

### Task 9: Build and document

- [x] `flutter build apk --release` on the server; copy the APK to `artifacts/android/`.
- [x] Update `README.md`, `docs/development/MOBILE_KZ_RU.md` (done), remove `apps/mobile` after the parity checklist.
- [x] Commit `feat: ship flutter client`.
