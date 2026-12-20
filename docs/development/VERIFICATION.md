# MVP verification record

Date:21 October2026, Asia/Aqtau. This is an execution record, not an inferred checklist.

## Commands executed

| Layer | Command | Observed result |
|---|---|---|
| Python dependencies | uv sync; uv sync --frozen | Locked Python3.12 environment installed |
| PostgreSQL | docker compose up -d --wait db | PostgreSQL17.6 healthy, persistent local volume |
| Migrations | uv run alembic upgrade head; uv run alembic check | Applied; no new upgrade operations detected |
| Backend/runtime tests | uv run pytest -q --tb=short | 63 passed in final integrated run (8.34 s), including two Docker configuration regressions; one dependency deprecation warning |
| Meaningful failure tests | tests/integration/test_process_recovery.py | Actual SIGKILL after claim, before commit and after commit; all3 pass |
| Ownership/replay/input | tests/integration/test_security_and_contract.py | Cross-owner reads/links/download denied; concurrent replay one effect; image byte/pixel/geometry guards; immutable ready/terminal rows |
| Review regressions | tests/integration/test_review_regressions.py | Watched stale observation, transient upload retry and cleanup regressions fail then pass |
| Runtime | uv run pytest tests/runtime -q |33 tests pass after source/projected-allocation guard; exact tensors of3 real crop images match preguard preprocessing |
| Lint | uv run ruff check server tests scripts ml | Passed in integrated run |
| Client | uv run python scripts/export_openapi.py; pnpm generate:client; pnpm typecheck | Actual OpenAPI export, generated client and both TS projects passed |
| Mobile flow | pnpm test:mobile |14 tests passed again in integrated run; native QA recorded separately |
| Expo compatibility | expo install --check; expo-doctor | Dependencies aligned;20/20 doctor checks passed |
| Android JS | expo export --platform android --output-dir dist |828 modules,2.6MB Hermes bundle, export success |
| Native build | Android Gradle assembleRelease, signature verification | Final ARM64 APK27,401,576 bytes built44s; v2 signature/native ARM64 library verified. Updated x86_64 APK installed in API30 emulator |
| Native emulator flow | Installed x86_64 APK on Android30 AOSP | Login → gallery JPEG → preview → upload/poll → real research candidates → feedback → history → private photo reopen passed; screenshots reviewed; no AndroidRuntime/ReactNativeJS error log |
| Live full chain | scripts/e2e.py with admitted wheat/potato/tomato images | All3 passed queued→running→completed, real candidates, inconclusive; replay preserved result; actorB denied |
| Docker packaging | bounded buildx build --load; isolated Compose backend on port8001 | Image built with frozen dependencies, nonroot user, API/worker healthy; actual wheat queued→running→completed with3 real candidates, inconclusive; replay and cross-owner denial passed |

## Evidence and limits

- Measured ML results, source licenses/provenance, quarantines, proxy-group limits and parity: [DATA_AND_MODEL](DATA_AND_MODEL.md) and model_reports JSON.
- Live run reports are private/local at runs/e2e-wheat.json, e2e-potato.json, e2e-tomato.json. These use public research samples, not agronomic diagnoses or independent national validation.
- Provider-backed OIDC login/refresh/revocation, a physical Android camera, independent Kazakhstan/source-held-out evaluation are not claimed.
- Tests run on a separate disposable agrovision_test database; local demo/history remains in agrovision.
- One dependency deprecation warning remains in Starlette's test client/AnyIO compatibility alias; it does not fail verification. No accuracy/latency claim is made from unit test success.

## Final integration rerun

Integrated source checks completed:63 Python tests passed,14 mobile tests passed, both TypeScript projects passed and Ruff passed. Native emulator E2E passed and final signed ARM64 artifact built. Docker smoke passed as recorded below. Main branch pushed successfully; source/packaging commit4951c34 passed hosted CI. Final evidence-only documentation commit follows without changing executable source.

### Executed Docker smoke

Built `agrovision-local:0.1` from the digest-pinned Python3.12.13 base with `uv sync --frozen --no-dev`; image ID `sha256:d4ec50add5475720d983c311e98730956d0ff916df8ce2079ab648913e0650de`. Build context was193.57kB, excluding local models, photos, datasets and credentials. Dedicated BuildKit container limits were verified as2GiB memory,2GiB total memory+swap (no extra swap),2 CPU cores. The global default builder was unchanged.

The isolated override used localhost8001, a separate `agrovision_docker_smoke` database and the Docker photo volume, so the existing local worker could not claim container jobs. API ran as nonroot `agrovision` with768MiB cap; separate worker with1GiB cap. Both started successfully after migrations. Catalog exposed wheat/potato/tomato with3 classes each and refused maize assessment capability. `scripts/e2e.py` using an admitted wheat photo observed queued→running→completed,3 real research candidates, mandatory inconclusive outcome, exact replay and denial of another owner. Private evidence: `runs/docker-build.log`, `runs/docker-smoke-start.log`, `runs/e2e-docker-wheat.json`.

After verification, only the smoke API/worker and dedicated builder were stopped. The local API/worker remained active, PostgreSQL remained available, and unrelated containers were untouched. Host available RAM after cleanup was9.49GiB. This is local Docker execution evidence, not a hosted CI/deployment claim.

## Remote handoff

Repository main: https://github.com/maqsatto/An-Intelligent-Computer-Vision-System-for-Plant-Disease-Diagnosis-in-Kazakhstan . Hosted [Verify MVP run39624323613](https://github.com/maqsatto/An-Intelligent-Computer-Vision-System-for-Plant-Disease-Diagnosis-in-Kazakhstan/actions/runs/39624323613) completed successfully for4951c34834a5276fe3d597a0c27e88d7cbfec22d: Python lint/tests, locked dependency installation, generated-client drift, both TypeScript projects, mobile tests and Android JS export. This is hosted source verification, not a hosted native APK build.

Final ARM64 APK is local at artifacts/android/agrovision-demo-arm64.apk; SHA2564195ad54c0777035727ab1d161d61c847811da951a91a772f5d6d88e03a6c2a1. It embeds the current LAN API192.168.8.61:8000. Local API/worker and PostgreSQL remain running. Emulator, Gradle, smoke API/worker and bounded builder are stopped.

## Model cases evaluation

The subsequent integrated Python run passed **73 tests**, including 10 evaluation regressions that require no local images, weights or GPU. Actual CPU replay covered the existing joint held-out 153 photos and PV held-out 88 photos; the paired comparison uses only 88 identical test SHA256s. [Measured cases](../evaluation/MEASURED_CASES.md) records errors, per-class/confusion results, deterministic perturbations, synthetic controls and bounded resources. These are additional local results; the earlier CI run and its commit above remain historical evidence, not a claim of a new hosted run.

## Current documentation-consistency verification

On 21 October 2026 (Asia/Aqtau), `uv run pytest -q --tb=short` passed **90 tests in 8.39 s**, followed by `pnpm test:mobile` with **14 passing tests**. This includes protocol consistency and evaluation regressions; it does not execute the planned ResNet18 experiment. The existing Starlette/AnyIO deprecation warning remains. The requirements matrix now links each current acceptance claim to the implemented checks and separates deferred functionality. Earlier test counts above are historical execution snapshots.

## Weather risk and Flutter client (13 December 2026)

Executed on the Windows workstation and the Linux build host (Arch under WSL2, `maqsat@desktop-dnugqmp-1`).

| Layer | Command | Observed result |
|---|---|---|
| Weather + web unit tests | `.venv/Scripts/python.exe -m pytest tests/weather tests/webapp tests/integration/test_risk_api.py -q` | 43 passed |
| 3-day forecast | `pytest tests/weather/test_service.py::test_forecast_has_three_days_with_daily_risks` | `forecast` contains `2026-06-01..03` with per-condition levels `high, high, medium` when day 3 is dry; unknown conditions omitted |
| Weather season analysis | live `assess()` against Open-Meteo (Almaty coordinates) | history: `days=7`, `rain_7d_mm=8.6`, `rain_14d_mm=34.9`, `wet_days_7d=3`, `mean_t_7d=-2.6`; `late_blight`: current `medium`, 0 favourable days, combined `medium` — cold but wet week |
| Python lint | `ruff check server tests webapp` | All checks passed |
| Real weather | `GET /api/risk?lat=43.24&lon=76.95&crop=potato` | Open-Meteo facts: t=-2.8 °C, RH=77.4 %, 15 wet hours, rain 2.3 mm, wind 3.6 m/s; `late_blight` risk `medium` (temperature outside 10-25 °C), `spray_ok=false` | 
| Real diagnosis plus weather | `POST /api/diagnose` with `webapp/static/samples/potato__late_blight.jpg` and coordinates | `confident`, `potato__late_blight` 94.5 %, weather block attached with the same facts |
| Live server-mode chain | `scripts`-style smoke script (`live_e2e.py`) against API + worker + KZ bundle on `127.0.0.1:8010` | auth ok; catalog 9 crops, potato assessable; observation created; photo `ready` (98,919 bytes); assessment `completed` by the worker; `potato__late_blight` score 0.9453; feedback saved; history contains the observation; `/v1/model` returns 8 crops |
| Flutter analyze | `flutter analyze` (Flutter 3.50.3 / Dart 3.14.3) | No issues found |
| Flutter tests | `flutter test` | 37 passed |
| Flutter local toolchain | Flutter SDK installed at `C:\src\flutter`, Android SDK `%LOCALAPPDATA%\Android\Sdk`, JDK from Android Studio | `flutter analyze` clean, `flutter test` 37 passed, `flutter config` points at the Windows SDK/JDK |
| Emulator server mode | Android 36 x86_64 AVD, live API + worker + KZ bundle, gallery photo | login → catalog 9 crops → `potato__late_blight` 94.5 % → attention map → feedback saved (`3` rows) → server history shows `Картофель · 13.12.2026 10:52 · 94.5%` → model card shows version, architecture, thresholds, limitations |
| Emulator on-device mode | Wi-Fi and mobile data disabled (`Active default network: none`) | bundled `potato.tflite` returned `Фитофтороз картофеля` 99.9 % with the field disclaimer and local history entry `99.9%`; no feedback card (no server assessment) |
| UI redesign | Expo visual language ported to Flutter (`lib/app/theme.dart`, `ui.dart`): login, hero home, result, history, model, weather card, feedback | `flutter analyze` clean, 37 Flutter tests pass; screens rebuilt on `SoftCard`/`GradientButton`/`Notice`/`Meter`; weather coordinates enterable manually when GPS has no fix |
| Offline queue (server mode) | `offline_queue_store_test`, `sync_queue_test`, `server_diagnosis_repository_test` | photo stored as `queue.json` + JPEG with client ids; FIFO sync reuses `client_observation_id`/`Idempotency-Key`, removes delivered items, keeps failed with error, stops on 401; home banner + 15 s auto-retry while open |
| Release APK | `flutter build apk --release --split-per-abi` (built locally on Windows with Flutter 3.50.3 + NDK 28.2.13676358) | arm64 APK 62,765,732 bytes, SHA256 `7f5bc3112d8c2d95fea17b4aa4acaedbedeee5f7e6ea0451fe3c76911e267464`; emulator x86_64 APK 65,940,557 bytes, SHA256 `f33f0663b84041eb9bab542a326f8adcccd79731367f3fb9a43152580b0032cf` |

Notes and limits:

- The live chain used a **disposable PostgreSQL 17 cluster** (`initdb`, trust auth, port 55432, data directory under the temporary folder); the system cluster on port 5432 was not touched. Migrations reached `20261129_kz_crops`. The API and the durable worker ran locally, and the worker log recorded `claimed`/`completed` for both runs. After verification the API, the worker and the disposable cluster were stopped. This is local Windows execution, not hosted CI and not a phone.

- The APK embeds `http://10.0.2.2:8000` for the Android emulator; rebuild with the computer's LAN origin for a phone. The universal APK is 112.3 MB; the arm64 split is 62.6 MB because the six TFLite models are bundled for offline mode.
- `tflite_flutter` needed its Kotlin target pinned to 11 to match its Java target, and AGP lint crashes on this JDK, so `checkReleaseBuilds` is off in the app module. Both workarounds are commented in the Gradle files; `flutter analyze` and the Dart tests remain the source-level gate.
- No physical phone was available: camera, on-device TFLite inference and geolocation permission flow are implemented and unit-tested, but not device-QA'd. The headless emulator verified both modes, history, model card and feedback; GPS returned no fix and the camera app was replaced by the gallery picker. `apps/mobile` was removed after this check.
- The arm64 artifact is at `artifacts/android/agrovision-flutter-arm64.apk` and the emulator artifact at `artifacts/android/agrovision-demo-x86_64.apk` (both ignored by Git).
- Weather thresholds remain `experimental: true` with `source: TODO`; the layer is advisory, not a diagnosis or a spray instruction.

