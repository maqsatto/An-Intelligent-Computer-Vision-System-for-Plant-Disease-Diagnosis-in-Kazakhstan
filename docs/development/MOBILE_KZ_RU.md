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

Flutter-клиент запускается с адресом API через `--dart-define`:

```powershell
cd apps/mobile_flutter
flutter run --dart-define=AGRO_API_URL=http://10.0.2.2:8010
```

Локальный HTTP разрешён только в демонстрационной сборке; для production нужен HTTPS.

Сборка и установка:

```powershell
flutter build apk --release --dart-define=AGRO_API_URL=http://<LAN-IP>:8010
```

Готовые APK: `artifacts/android/agrovision-flutter-arm64.apk` (телефон) и
`artifacts/android/agrovision-demo-x86_64.apk` (эмулятор). Оба подписаны debug-ключом
и предназначены только для демонстрации.

## Что проверено

На эмуляторе Pixel 9 API 36 пройден серверный сценарий против живого API + worker +
KZ-бандла: вход, каталог, фото из галереи, очередь/обработка, результат картофеля
(фитофтороз, 94,5 %), карта внимания, отзыв, история, экран модели. Отдельно проверен
локальный режим с полностью отключённой сетью: TFLite дал 99,9 % и записал историю
на устройство. Признаки двойной кодировки кириллицы в UI исправлены, добавлен тест-страж.
Камера и GPS в headless-эмуляторе недоступны; физический телефон и полевая точность
не проверялись.
