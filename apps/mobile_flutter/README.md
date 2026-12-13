# AgroVision KZ — Flutter-клиент

Один Android-клиент с двумя явными режимами диагностики:

| Режим | Модель | Культуры | Аккаунт | История |
|---|---|---|---|---|
| `server` | KZ-ансамбль на сервере | 8 (пшеница, подсолнечник, кукуруза, картофель, томат, огурец, яблоня, виноград) | нужен | серверная |
| `onDevice` | TFLite на телефоне | 6 (яблоня, вишня, кукуруза, виноград, картофель, томат) | не нужен | на устройстве |

Результат в обоих режимах — исследовательская гипотеза, а не диагноз. В локальном режиме
модель обучена на лабораторных фото PlantVillage и не имеет reject-класса: низкая
уверенность означает «переснимите», а не «это не растение».

## Запуск

```bash
flutter pub get
flutter run --dart-define=AGRO_API_URL=http://10.0.2.2:8000
```

`AGRO_API_URL` — origin API без `/v1`. Для телефона в той же сети используйте LAN-IP
компьютера. Локальный HTTP разрешён в манифесте только для демонстрационной сборки;
для production нужен HTTPS и release-подпись.

Модели для локального режима кладутся в `assets/models/<crop>.tflite` и **не коммитятся**
(см. `assets/models/README.txt`).

## Архитектура

Feature-first Clean Architecture: `lib/features/<feature>/{domain,data,presentation}`.

- `domain` — сущности, интерфейсы репозиториев, use cases; без Flutter, HTTP и TFLite;
- `data` — DTO, HTTP/TFLite-адаптеры, файловое хранилище, реализации репозиториев;
- `presentation` — Riverpod-контроллеры и виджеты; бизнес-логики в виджетах нет.

Переключение режимов явное: `DiagnoseLeaf` выбирает источник по `DiagnosisMode`,
никакого автоматического fallback. Каждый результат несёт `Provenance` (модель и режим).

## Проверки

```bash
flutter analyze
flutter test
```

Сборка демонстрационного APK:

```bash
flutter build apk --release --dart-define=AGRO_API_URL=http://<LAN-IP>:8000
```
