# Android: режим KZ-модели

Приложение — Flutter-клиент `apps/mobile_flutter` с двумя режимами: онлайн (KZ-ансамбль
на сервере, нужен аккаунт) и локальный (TFLite на телефоне, без аккаунта и сети).
Инструкция по запуску и архитектуре — [apps/mobile_flutter/README.md](../../apps/mobile_flutter/README.md).

Нативное приложение использует тот же ансамбль из восьми культур, что и веб-демо:
пшеница, подсолнечник, кукуруза, картофель, томат, огурец, яблоня, виноград
и режим «Авто». Результат носит предварительный характер и не является
подтверждённым диагнозом.

## Клиент

```bash
cd apps/mobile_flutter
flutter pub get
flutter run --dart-define=AGRO_API_URL=http://10.0.2.2:8010
```

Для телефона укажите LAN-IP компьютера. Локальный HTTP разрешён только в
демонстрационной сборке; для production нужен HTTPS. Модели для локального режима
кладутся в `apps/mobile_flutter/assets/models/<crop>.tflite` и не коммитятся.

## Сервер

В локальном `.env`:

```dotenv
AGRO_KZ_BUNDLE_DIR=webapp/models/active
AGRO_KNOWLEDGE_PATH=webapp/knowledge.json
AGRO_ENVIRONMENT=development
```

Бандл `webapp/models/active` не входит в Git. Запустите API и worker:

```powershell
uv run alembic upgrade head
uv run uvicorn agrovision.asgi:app --host 0.0.0.0 --port 8010 --no-access-log
uv run python -m agrovision.assessments.worker
```

Первый запрос после старта worker загружает ансамбль, поэтому может занять
до минуты. Проверка каталога:

```powershell
Invoke-RestMethod http://127.0.0.1:8010/v1/catalog
Invoke-RestMethod http://127.0.0.1:8010/v1/model
```

## Приложение

`apps/mobile/.env` для эмулятора:

```dotenv
EXPO_PUBLIC_API_URL=http://10.0.2.2:8010
EXPO_PUBLIC_AUTH_MODE=password
EXPO_PUBLIC_ALLOW_CLEARTEXT=1
```

`EXPO_PUBLIC_ALLOW_CLEARTEXT=1` нужен только для локального HTTP. В
production-сборке используйте HTTPS и оставьте флаг выключенным.

Сборка и установка:

```powershell
pnpm --filter @agrovision/mobile android
```

На Windows с очень длинным путём к репозиторию нативная сборка может
упереться в ограничение CMake на длину пути. В этом случае используйте
короткий путь/копию проекта или готовый APK. Локальный APK:
`artifacts/android/agrovision-demo-x86_64.apk`. Он подписан debug-ключом и
предназначен только для демонстрации.

## Что проверено

На эмуляторе Pixel 9 API 36 пройден сценарий: вход, «Авто», выбор фото листа,
загрузка, очередь/обработка, результат томата (поздний фитофтороз, 95,2 %),
карта внимания, агрономические рекомендации, история и экран модели. Ошибок
React Native/Android в logcat не было. Физический телефон и полевая точность
не проверялись.
