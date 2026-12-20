# AgroVision

Android MVP for **An Intelligent Computer Vision System for Plant Disease Diagnosis in Kazakhstan**.

Expo / React Native mobile, FastAPI API, PostgreSQL durable worker and an independent ONNX runtime, plus a standalone **web demo** (`webapp/`, no database) served by FastAPI with the KZ-agrosector model — see [Web demo](#web-demo-kazakhstan-agrosector-model).

The system helps farmers, field workers and agronomists record visible leaf symptoms and revisit observations with the original photograph and model version. The project investigates how crop information affects recognition when the source of photographs changes. Expected outcomes are a reproducible evaluation, documented limits and an Android observation workflow; a confirmed agronomic diagnosis is outside the current release.

| Team member | Responsibility | Account |
|---|---|---|
| Сыртбай Мақсат Берікұлы | Android client, API, worker, storage, integration and infrastructure | [maqsatto](https://github.com/maqsatto) |
| Матығұл Қайсар Алмасұлы | Data audit, label mapping, models, experiments, evaluation and export | [v2207function](https://github.com/v2207function) |

Scientific supervisor: **Кутпанова Зарина Алмабековна**.

[YouTrack project](https://maqsatto-qaisar.youtrack.cloud/projects/AIC/issues) · [Figma prototype](https://www.figma.com/design/07cVYgjO4tZw4IaR7kUxEz) · [Project scope](docs/PROJECT_OVERVIEW.md).

The current local research bundle was actually trained on admitted PlantVillage and Wheat Leaf Dataset images: **3 crops, 9 source-label classes**. It returns exploratory candidates and always abstains (`inconclusive`). It is **not a validated diagnostic release** and does not establish accuracy in Kazakhstan. Production refuses research/synthetic models; absent validated models return `503 model_unavailable` without creating a job.

## Web demo (Kazakhstan agrosector model)

A self-contained browser UI (Russian) for leaf-photo diagnosis: crop selector or automatic crop detection, camera/file upload, ranked candidates with calibrated confidence, "uncertain" / "not recognized" states, photo-quality warnings, agronomic notes, local history and a model/benchmark page. It covers **wheat, sunflower, maize, potato, tomato, cucumber, apple and grape** and has an explicit rejection class for other plants and non-plant images.

```powershell
# the ONNX bundle is not in Git: copy it to webapp/models/active (see docs/development/WEB_DEMO_RU.md)
./scripts/run_web.ps1          # Windows;  ./scripts/run_web.sh on Linux/macOS
# open http://127.0.0.1:8080
```

Measured (held-out, never trained on): 99.3 % on lab-like test photos, 78 % on real PlantDoc field photos, 75 % across all conditions and 87 % crop identification on independent in-the-wild web photos (wheat 93.5 %), 94 % of other-plant photos rejected. **No photograph from Kazakhstan was available**, so applicability to Kazakhstani fields is not established; results are hypotheses, not diagnoses. The "wild" weights use PlantWild (CC BY-NC-ND 4.0, non-commercial research) and are not distributed; a data-clean fallback bundle is described in the benchmark report.

Training, model comparison (9 backbones) and honest limits (lab vs. field accuracy): [docs/development/KZ_MODEL_BENCHMARK.md](docs/development/KZ_MODEL_BENCHMARK.md) and the Russian demo guide [WEB_DEMO_RU.md](docs/development/WEB_DEMO_RU.md). Pipeline code: `ml/kz/`.

## Native Android KZ mode

The Flutter client in `apps/mobile_flutter` is the new Android app: one APK with two
explicit modes — the server KZ ensemble (8 crops, account, server history) and an
on-device TFLite model (6 crops, no account, device history). Structure, run
instructions and the mode contract: [apps/mobile_flutter/README.md](apps/mobile_flutter/README.md).

The Expo client was removed after the Flutter client passed the emulator parity check
(server mode against a live API+worker+KZ bundle, on-device TFLite with the network
disabled, server and device history, model card, feedback). Camera hardware and
GPS were not available in the headless emulator; a phone check remains the last step.

The Android client can use the same eight-crop KZ ensemble as the web demo while
keeping personal accounts, private photos and owner-scoped history. In a local
development environment set:

```dotenv
AGRO_KZ_BUNDLE_DIR=webapp/models/active
AGRO_KNOWLEDGE_PATH=webapp/knowledge.json
```

The catalog then exposes `auto`, wheat, sunflower, maize, potato, tomato,
cucumber, apple and grape through the existing durable assessment worker. The
result includes a research status, up to three calibrated candidates, crop
mismatch and quality warnings, agronomic guidance, an attention map and the
model version. It remains an unvalidated research hypothesis and is not a
confirmed diagnosis. The KZ bundle is refused in production; model files stay
outside Git.

The emulator build is in `artifacts/android/agrovision-demo-x86_64.apk` (debug-signed
local demonstration) and the phone build in `artifacts/android/agrovision-flutter-arm64.apk`.
They embed `http://10.0.2.2:8010`; rebuild with `--dart-define=AGRO_API_URL=http://<LAN-IP>:8010`
for a phone. Local HTTP is enabled for the demonstration build only. Verification details
are in [VERIFICATION.md](docs/development/VERIFICATION.md); Russian launch instructions are
in [MOBILE_KZ_RU.md](docs/development/MOBILE_KZ_RU.md).

## Show the MVP

[Краткая инструкция для демонстрации на русском](docs/development/DEMO_RU.md).

1. Start API, PostgreSQL and worker with the commands below.
2. Install the Android APK from `artifacts/android/` on an emulator or phone; build from `apps/mobile_flutter` when the API origin changes.
3. Sign in with a personal account or an operator-issued development bearer, choose `Авто` or one of the eight crops, take one leaf photo, preview and send. Upload, queued/running and completed/failed are separate states.
4. Read the research candidates and limitations, open your history, optionally leave feedback. Feedback never rewrites the prediction or becomes ground truth.
5. Switch to the local mode to run the small TFLite model on the phone without a network or account.

A phone must reach the computer's API origin on the same network. The demo APK embeds its API address at build time; rebuilding is necessary when that address changes. In server mode a photo captured while the API is unreachable is stored in a local queue (`agrovision_queue/`) with stable client ids and sent automatically when the connection returns; while queued the app shows a banner with a manual «Отправить» button. The queue drains while the app is open (a 15 s retry timer), not from a background OS worker.

## Local setup

Verified environment: Linux/Windows, Python **3.12.13**, uv **0.13.8**, Node **26.13.1**, pnpm **11.25.0**, PostgreSQL **17.6**, Expo **55.0.32**, RN **0.83.10**, React **19.2.0**. Python and JS dependencies are locked. GPU training is optional and separate from API verification.

```bash
python3 scripts/setup_local.py       # private ignored .env; never overwrites an existing one
uv sync --frozen
pnpm install --frozen-lockfile
docker compose up -d --wait db
uv run alembic upgrade head
```

`setup_local.py` explicitly selects a development-only synthetic infrastructure demo. Its result is always inconclusive and the app displays the development warning. To select the real locally trained research bundle instead:

```bash
uv run python scripts/use_research_bundle.py artifacts/pilot-joint-efficientnet-b0-seed17
```

Models and datasets are deliberately **not in Git**. On another checkout, follow [ML reproduction](ml/README.md) to acquire the admitted sources and train/export a new bundle; do not fabricate weights or claim model support from the crop names.

Run in two terminals:

```bash
uv run uvicorn agrovision.asgi:app --host 0.0.0.0 --port 8000 --no-access-log
uv run python -m agrovision.assessments.worker
```

On this Linux desktop, `AGRO_API_HOST=0.0.0.0 scripts/start_local.sh` starts/restarts the same local services under per-process-tree memory caps. The script uses a systemd user session. Inspect with `systemctl --user status agrovision-api agrovision-worker`; stop with `systemctl --user stop agrovision-api agrovision-worker`. Avoid starting duplicate manual processes on the same port.

Issue the local demo token without logging it:

```bash
uv run python scripts/dev_token.py --subject demo-user --output /tmp/agrovision-demo-token
```

Paste its value into the development login. It expires after 24 hours and is never committed. Development credentials are refused in production. For production, configure HTTPS OIDC issuer/JWKS/audience and mobile AuthSession client/redirect; actual provider login/refresh/revocation requires provider-specific integration verification. The API checks signature, issuer, audience and expiration; owner comes from the verified subject, never client `user_id`.

Interactive API docs: [localhost:8000/docs](http://127.0.0.1:8000/docs). Runtime modes/capabilities: `/v1/catalog`.

## Checks

```bash
uv run ruff check server tests scripts ml
uv run pytest -q
uv run alembic check
uv run python scripts/export_openapi.py
pnpm generate:client
pnpm typecheck
cd apps/mobile_flutter && flutter analyze && flutter test
```

Tests use a separate local `agrovision_test` database. PostgreSQL role needs permission to create that disposable test database; the local Docker profile provides it. They do not delete the application's `agrovision` database or user photos. CI verifies the same layers and generated-client drift; GPU/data downloads are not required. A passed local run is not a claim that hosted CI or phone QA ran.

Live API + **separate running worker**, using a local admitted sample:

```bash
uv run python scripts/e2e.py 'data/images/D05/wheat_leaf/stripe_rust/lolr(1).JPG' --crop wheat
```

This creates a real owner-scoped research observation, validates image download, waits for the committed result, verifies idempotent replay and denies a second actor. Detailed local reports remain in ignored `runs/`.

## Docker backend profile

`compose.yaml` always offers the bounded PostgreSQL service. The opt-in `backend` profile builds API/worker with shared persistent private photo storage. Stop local API/worker before binding Docker's same port.

```bash
docker compose --profile backend up -d --build --wait
```

For an existing research artifact, explicitly set `AGRO_DOCKER_RESEARCH_BUNDLE_DIR=/app/artifacts/pilot-joint-efficientnet-b0-seed17` in the private `.env`. `AGRO_BIND_ADDRESS=0.0.0.0` allows a local phone to connect; default bind is loopback. Production environment is fail-closed and requires real OIDC settings and a properly restricted DB role; the local container DB role is a development administrator. [Verification report](docs/development/VERIFICATION.md) distinguishes configuration checks from actual container builds/runs.

## Reliability and data boundaries

- Observation/photo stable UUIDs and owner-scoped assessment idempotency survive a lost response; changed semantic body returns 409. Assessment and job commit atomically.
- Claim uses short PostgreSQL transactions and `SKIP LOCKED`. Inference and image/model IO happen outside transaction locks in a supervised bounded subprocess. Reclaim/finalize share observation → assessment → job lock order and compare the current lease token/deadline.
- Default: 3 attempts, 60 s lease, 30 s total predictor budget, bounded exponential backoff. Even death on the final attempt becomes an explicit failure. At-least-once computation, one immutable committed result.
- Private photos: actual JPEG/PNG decode, 10 MiB/20 MP source and4 MP projected resize limits, EXIF/RGB normalization and stripped metadata. Two upload slots bound image memory; saturation returns 429/Retry-After. Ready image bytes/metadata and terminal assessment inputs/results are guarded in PostgreSQL.
- Every personal read/write/download checks ownership and tombstones. A signed download URL still needs the owner's bearer. Upload leases recover interrupted reservations. Cleanup removes tombstoned/abandoned blobs and revisits late/orphan writes without unbounded directory buffering.
- User images are not automatically training data. No datasets, weights, private photos, credentials or signing keys go into Git.

## Documents and next increment

- [Measured model cases and paired comparison](docs/evaluation/MEASURED_CASES.md).
- [Measured data/model report](docs/development/DATA_AND_MODEL.md), [mobile report](docs/development/MOBILE_REPORT.md), [verification](docs/development/VERIFICATION.md).
- [Foundation](docs/foundation/README.md), [API contract](docs/foundation/contracts/API_CONTRACT.md), [implementation decisions](docs/development/IMPLEMENTATION.md).

Next bounded increment: evaluated model/policy admission, independent external/local assessment, reviewed annotation/feedback workflow, localization (Kazakh), and only later a web client. The persistent offline upload queue for the Flutter client is implemented (local files + stable client ids, auto-retry every 15 s while open); background OS sync and account-switch tests remain open.
