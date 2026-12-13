# Weather risk layer — Implementation Plan

> **Execution status (2026-12-13):** implemented and verified. `uv run pytest tests/weather
> tests/webapp tests/integration/test_risk_api.py -q` → 38 passed; `ruff check` clean; real
> `GET /api/risk` against Open-Meteo returned facts/risks, and `POST /api/diagnose` with
> coordinates returned the diagnosis plus the weather block. Commit `2f5ad8b`.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add one honest, source-labelled weather→disease-risk layer, served by the main API and reused by the web demo and the Flutter client.

**Architecture:** A pure evaluation module (`rules.py`), an HTTP adapter to Open-Meteo with a short TTL cache (`client.py`), and a service that assembles the response (`service.py`). The rule table lives in `webapp/knowledge.json`, next to the condition copy, so it is editable without code. `GET /v1/risk` exposes it; the web demo calls the same code.

**Tech Stack:** Python 3.12, FastAPI, httpx, pytest, ruff.

**Spec:** `docs/development/WEATHER_RISK.md`

## Global Constraints

- Rules live in `webapp/knowledge.json` under `risk_rules`; no duplicate rule tables in code.
- Thresholds stay `experimental: true` with `source: "TODO"` until an agronomist/publication is named.
- Coordinates are rounded to 0.1° and never persisted or logged.
- Weather failure never fails a diagnosis: callers degrade to "no weather block".
- `line-length = 110`, ruff select `E4,E7,E9,F,I` (from `pyproject.toml`).
- No network in tests; mock `httpx.get`.

## Review Focus

- Missing/null fields in the Open-Meteo payload must produce `null` facts, not a crash.
- A crop with no rule must return an empty risk map, not `low`.
- A stale/expired cache entry must be refetched, not served forever.
- `lat`/`lon` outside valid ranges must be rejected with 422, not silently rounded.
- A weather outage during `/api/diagnose` must still return the diagnosis with `"weather": null`.

---

### Task 1: Rules in knowledge.json + pure evaluation

**Files:**
- Modify: `webapp/knowledge.json` (add top-level `risk_rules`)
- Create: `server/agrovision/weather/__init__.py`
- Create: `server/agrovision/weather/rules.py`
- Test: `tests/weather/test_rules.py`

**Interfaces:**
- Produces: `evaluate(condition: str, facts: dict, rules: dict) -> dict | None` returning
  `{"level": "low"|"medium"|"high", "temperature_ok": bool, "humidity_ok": bool, "why": str, "source": str}`,
  and `validate_rules(rules: dict) -> None` raising `ValueError` on a malformed table.

- [ ] **Step 1: Write the failing tests** — fixed facts dicts; assert `high` when both conditions hold,
  `medium` when exactly one holds, `low` when neither, `None` for an unknown condition, and `ValueError`
  for a rule with neither `wet_hours` nor `rh_mean`.
- [ ] **Step 2: Run** `uv run pytest tests/weather/test_rules.py -v` — expect import error.
- [ ] **Step 3: Implement** `rules.py` (pure, no imports outside stdlib) and add `risk_rules` to
  `knowledge.json` with the seven rules from the spec table, each with `why`, `source: "TODO"`,
  `experimental: true`.
- [ ] **Step 4: Run the tests** — expect PASS.
- [ ] **Step 5: Commit** `feat: add weather risk rules and evaluator`.

### Task 2: Open-Meteo client with cache

**Files:**
- Create: `server/agrovision/weather/client.py`
- Test: `tests/weather/test_client.py`

**Interfaces:**
- Produces: `fetch_weather(lat: float, lon: float, *, now: float | None = None) -> tuple[dict, int]`
  returning `(hourly, utc_offset_seconds)`, raising `WeatherUnavailable`, TTL 900 s keyed by
  `(round(lat, 1), round(lon, 1))`; `clear_cache() -> None` for tests.
- Consumes: `httpx.get`, `API = "https://api.open-meteo.com/v1/forecast"`, timeout 6 s.

- [ ] **Step 1: Failing tests** — a fake `now` clock: two calls within TTL hit HTTP once; after TTL it
  refetches; `httpx.HTTPError` becomes `WeatherUnavailable`; malformed payload raises `WeatherUnavailable`.
- [ ] **Step 2: Run** — expect failure.
- [ ] **Step 3: Implement** with `time.monotonic()` and a module `Lock`.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat: fetch open-meteo weather with ttl cache`.

### Task 3: Service — facts, risks, spray window

**Files:**
- Create: `server/agrovision/weather/service.py`
- Test: `tests/weather/test_service.py`

**Interfaces:**
- Produces: `assess(lat: float, lon: float, conditions: Sequence[str], rules: Mapping[str, dict],
  *, fetch=fetch_weather) -> dict` with the exact JSON shape from the spec
  (`source`, `fetched_at`, `location`, `facts`, `conditions`→`risks`, `spray_ok`, `rules_version`, `experimental`).
- Produces: `features(hourly: dict, utc_offset: int, now: datetime | None) -> dict` — means over the past
  48 h, wet hours, next-24 h rain and max wind; `None` when there is no data.

- [ ] **Step 1: Failing tests** — a fixture where the current index yields known means; assert
  `t_mean_48h`, `wet_hours_48h`, `rain_next_24h_mm`, `spray_ok is False` when wind > 5; assert risks only
  for conditions present in `rules`.
- [ ] **Step 2: Run** — expect failure.
- [ ] **Step 3: Implement**, injecting `fetch` for tests.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat: assemble weather risk response`.

### Task 4: `GET /v1/risk`

**Files:**
- Modify: `server/agrovision/app.py` (new route after `/v1/model`)
- Modify: `server/agrovision/schemas.py` (`RiskRead`)
- Test: `tests/integration/test_risk_api.py`

**Interfaces:**
- Consumes: `catalog.active_kz_bundle(settings)` for `crop → condition ids`; `load_knowledge(settings)`;
  `weather.service.assess`.
- Produces: `GET /v1/risk?lat&lon&crop` → `RiskRead`; 422 `unknown_crop`; 503 `model_unavailable`
  when no KZ bundle; 503 `weather_unavailable` on upstream failure.

- [ ] **Step 1: Failing tests** — monkeypatched bundle/knowledge/service: 200 shape, 422 for an unknown
  crop, 503 when `assess` raises `WeatherUnavailable`, and latitude 91 rejected.
- [ ] **Step 2: Run** — expect 404/validation failure.
- [ ] **Step 3: Implement** the route with `Query(ge=-90, le=90)` / `Query(ge=-180, le=180)`.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat: expose weather risk endpoint`.

### Task 5: Web demo uses the same code

**Files:**
- Delete: none (no `webapp/weather.py` was merged)
- Modify: `webapp/app.py` (`/api/risk`, `lat`/`lon` on `/api/diagnose`)
- Modify: `webapp/static/app.js` (weather card, geolocation opt-in)
- Test: `tests/webapp/test_web_demo.py` (weather present/absent, outage tolerated)
- Modify: `docs/development/WEB_DEMO_RU.md`

- [ ] **Step 1: Failing tests** — `client.post("/api/diagnose", data={"lat": "43.2", "lon": "77.0"})`
  includes `weather` when the service is stubbed; a raising service still returns 200 with `weather: null`.
- [ ] **Step 2: Run** — expect failure.
- [ ] **Step 3: Implement** the thin routes calling `agrovision.weather`, plus a checkbox-driven
  geolocation (no prompt on every analysis) and the "ориентировочно" card.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Update the doc** with the threshold table and the honesty note.
- [ ] **Step 6: Commit** `feat: show weather risk in the web demo`.

### Task 6: Verification

- [ ] `uv run ruff check server tests webapp` → clean.
- [ ] `uv run pytest -q` → all pass.
- [ ] `uv run python scripts/export_openapi.py` then `pnpm generate:client` → no drift (commit both if changed).
