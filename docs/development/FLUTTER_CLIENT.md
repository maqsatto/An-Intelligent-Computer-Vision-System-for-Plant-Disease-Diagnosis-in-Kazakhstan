# Flutter-клиент AgroVision — дизайн

Статус: реализовано (этапы 0–4), проверено на эмуляторе; React Native-клиент удалён. Дата: 2026-12-13.
Связанные документы: [WEATHER_RISK.md](WEATHER_RISK.md), [MOBILE_REPORT.md](MOBILE_REPORT.md), [MOBILE_KZ_RU.md](MOBILE_KZ_RU.md).

## Визуальный язык

Дизайн перенесён из удалённого Expo-клиента (его `theme.ts` восстановлен из Git):
глубокий зелёный `#1B6B3A` / `#104D29`, градиент кнопок `#2C8F55 → #1B6B3A`, фон `#F5F8F2`,
карточки с радиусом 20–22 px и мягкой тенью, hero-блок с орбами и пилюлей «Исследовательский режим».
Палитра и компоненты живут в `lib/app/theme.dart` и `lib/app/ui.dart` (`SoftCard`, `GradientButton`,
`Notice`, `Meter`, `StatusBadge`, `SectionTitle`). Экраны входа, главный, результата, истории,
модели, погодная карточка и отзыв собраны на этих компонентах.

Для локальной сборки на Windows Flutter SDK 3.50.3 установлен в `C:\src\flutter`
(Android SDK — `%LOCALAPPDATA%\Android\Sdk`, JDK — `jbr` Android Studio).

Реализация: `apps/mobile_flutter/` (см. её README). Проверено на сервере сборки:
`flutter analyze` без замечаний, `flutter test` — 28 тестов, release-APK собирается
(модели TFLite кладутся в `assets/models/` вне Git). Серверный режим проверен дважды:
контрактными тестами с `MockClient` и живой цепочкой API + worker + KZ-бандл
(логин → observation → фото → assessment → feedback → история, см. `VERIFICATION.md`).
Камера и офлайн-модель на телефоне ещё не проверялись.

## Зачем

Сейчас в репозитории два клиента: наш `apps/mobile` (Expo / React Native) и отдельное Flutter-приложение
сокомандника (`plant_doctor`), которое живёт своей жизнью — офлайн-TFLite, свой каталог, своя история,
ни API, ни аккаунтов. Это два продукта вместо одного: одна и та же работа делается дважды, а демонстрация
распадается на «серверную» и «телефонную» половины.

Решение: оставить **один Flutter-клиент**, взяв приложение сокомандника за основу UI и данных, и перенести
в него наш серверный слой (auth, загрузка фото, durable-джоба, owner-scoped история, KZ-каталог из 8 культур).
React Native после достижения паритета удаляется.

Второе требование: **два явных режима диагностики** в одном APK.

| Режим | Модель | Культуры | Аккаунт | История | Сеть |
|---|---|---|---|---|---|
| `server` | KZ-ансамбль на сервере (ONNX) | 8: wheat, sunflower, maize, potato, tomato, cucumber, apple, grape | нужен | серверная, owner-scoped | нужна |
| `onDevice` | маленькая TFLite-модель на телефоне | 6: apple, cherry, corn, grape, potato, tomato | не нужен | локальная | не нужна |

## Цели

- один клиент и один дизайн на оба режима;
- паритет с `apps/mobile` по: вход (dev-bearer и email/пароль), каталог 8 культур, загрузка фото,
  polling асессмента, до трёх кандидатов с калиброванной уверенностью, quality flags, crop mismatch,
  агрономические рекомендации, attention map, история/удаление, экран модели;
- офлайн-режим: TFLite на устройстве, локальная история, честная маркировка происхождения;
- Clean Architecture: домен без Flutter, данные заменяемы, UI без бизнес-логики;
- тесты без устройства и без сети.

## Не цели

- iOS-релиз (код остаётся переносимым, QA под iOS не делаем);
- фоновая синхронизация при закрытом приложении (очередь отправляется, пока приложение открыто);
- обучение новых моделей и изменение заявленных метрик;
- замена сервера или web-демо;
- офлайн-инференс для wheat / sunflower / cucumber — моделей для них нет.

## Анти-цели

- **молчаливый** переход между режимами: происхождение результата всегда однозначно;
- выдавать лабораторную точность PlantVillage за полевую;
- класть веса моделей в Git;
- бизнес-логика в виджетах и `setState`-спагетти.

## Ограничения

- Flutter 3.50.3 / Dart 3.14.3, JDK 17, Android SDK 36 — ставятся в `~/.cache/agrovision/` на
  `maqsat@desktop-dnugqmp-1` (сборки идут там);
- контракт API генерируется из сервера: новые ручки проходят через `scripts/export_openapi.py`
  и проверку дрейфа `pnpm generate:client`;
- KZ-бандл и `.tflite` — вне Git; в `.gitignore` добавляется `*.tflite` и каталог моделей клиента;
- исследовательский дисклеймер обязателен на каждом экране результата.

## Рассмотренные подходы

- **A. Приложение сокомандника как база + перенос нашего серверного слоя (выбран).** Уже есть каталог,
  история, результат, препроцессинг TFLite и обучающий пайплайн. Переносим auth/upload/polling/каталог
  сервера. Дешевле всего и убирает дублирование.
- **B. Оставить RN, забрать только ассеты и тексты.** Не решает задачу «один клиент», Flutter не появляется.
- **C. Чистый Flutter-rewrite с нуля.** Дороже A, переписывает уже работающие экраны; оправдан только если
  код сокомандника непригоден — он пригоден.

## Архитектура

Feature-first Clean Architecture. Каждая фича — три слоя; зависимости идут только внутрь.

```
apps/mobile_flutter/
  lib/
    main.dart
    app/                      # MaterialApp, роутер, тема, провайдеры
    core/
      config/                 # AppConfig: origin API, auth mode, флаги сборки
      error/                  # sealed Failure, Result<T>, AppException
      http/                   # ApiClient, ApiError, Retry-After
      utils/                  # image bytes, форматирование
    features/
      auth/
        domain/               # Session, AuthRepository (интерфейс), SignIn, SignOut, RestoreSession
        data/                 # TokenDto, AuthApi, SecureTokenStore, AuthRepositoryImpl
        presentation/         # AuthController, LoginScreen
      catalog/
        domain/               # Crop, Condition, CatalogRepository, LoadCatalog, LabelMapper
        data/                 # ServerCatalogSource, BundledCatalogSource (crops.json), CropIdAliases
        presentation/         # CatalogController, CropChips
      diagnosis/
        domain/               # Diagnosis, Candidate, Provenance, DiagnosisMode, DiagnosisRepository,
                              # DiagnoseLeaf, ExplainLeaf
        data/server/          # ServerDiagnosisRepository (observation → photo → assessment → poll)
        data/ondevice/        # TfliteDiagnosisRepository, TfliteClassifier, ModelAssetResolver
        presentation/         # DiagnosisController, HomeScreen, ResultScreen, ModeSwitch, карточки
      history/
        domain/               # HistoryItem, HistoryRepository, LoadHistory, DeleteEntry
        data/                 # ServerHistoryRepository, LocalHistoryStore (JSON + файлы фото)
        presentation/         # HistoryController, HistoryScreen
      model/
        domain/ data/ presentation/
      settings/
        domain/               # SettingsRepository (режим, порог)
        data/ presentation/
```

Правила:

- `domain` — только Dart, без `package:flutter`, без `http`, без `tflite_flutter`; сущности иммутабельны;
- интерфейсы репозиториев объявлены в `domain`, реализации — в `data`;
- DTO и JSON живут только в `data`; наружу отдаются сущности;
- ошибки пересекают границы как `Failure` (sealed), исключения не выходят из `data`;
- состояние — `flutter_riverpod`; контроллеры держат сценарии, виджеты только рисуют.

### Маршрутизация режимов

`DiagnosisRepository` — интерфейс домена. Реализация `ModeAwareDiagnosisRepository` выбирает источник по
`DiagnosisMode` из настроек. Никакого автоматического fallback: каждый переход пользователь делает явно.

| Ситуация | Поведение |
|---|---|
| `onDevice`, модель культуры отсутствует | `Failure.modelMissing(crop)` + CTA «Открыть онлайн-режим» |
| `onDevice`, уверенность ниже порога | «Низкая уверенность, переснимите» — **не** «это не растение» |
| `server`, нет сети | `Failure.networkUnavailable` + CTA «Открыть локальный режим» |
| `server`, 401 | редирект на вход, фото не теряется |
| `server`, 429 | показываем `Retry-After`, кнопка «Повторить» |

Важное следствие: офлайн-модели не имеют reject-класса, поэтому в локальном режиме **запрещён** вывод
«не похоже на растение» и любая формулировка диагноза; только «наиболее похожие классы» и просьба переснять.

### Происхождение результата

`Diagnosis` несёт `Provenance { mode, modelName, modelVersion, crop, latencyMs }`.

- сервер: имя и версия из ответа `/v1/assessments/{id}` + бейдж «Серверная модель KZ»;
- устройство: «Локальная модель PlantVillage · 6 культур · в поле не проверялась».

### Маппинг меток

Сервер: `potato__late_blight`. Локально: `potato_late_blight`. Чистая функция + таблица алиасов культур
(`corn` → `maize`; локальная `cherry` не имеет серверного аналога). Маппинг покрыт юнит-тестами.

### Офлайн-очередь (серверный режим)

Если при анализе в серверном режиме API недоступен (`NetworkFailure`/`TimeoutFailure`), снимок не теряется:
он сохраняется в `agrovision_queue/` (JSON-индекс + JPEG) вместе с заранее сгенерированными client id —
`client_observation_id`, `client_photo_id` и `Idempotency-Key`. `SyncQueue` отправляет очередь FIFO,
переиспользуя эти id, поэтому повтор после перезапуска приложения не создаёт дубль наблюдения;
успешные элементы удаляются, ошибки помечаются, на `401` очередь останавливается до входа.
Главный экран показывает баннер «Очередь: N снимков ждут отправки» с кнопкой «Отправить» и автоматически
повторяет попытку каждые 15 секунд, пока приложение открыто; после отправки — снекбар «Отправлено из
очереди: N». Покрыто тестами `offline_queue_store_test`, `sync_queue_test` и проверкой client id в
`server_diagnosis_repository_test`. Ограничение: отправка идёт только при открытом приложении (фоновый
воркер ОС не используется).

## Пакеты

`flutter_riverpod`, `http`, `flutter_secure_storage`, `image_picker`, `image`, `tflite_flutter`,
`path_provider`, `intl`. Версии фиксируются в плане. Никаких codegen-пакетов: DTO пишутся руками,
схема сервера остаётся источником истины в `packages/api-client`.

## Тестирование

- юнит-тесты домена на фейковых репозиториях (без Flutter);
- тесты маппинга меток, режимов, `Failure`-матрицы;
- тесты репозиториев на `MockClient` (http) — без сети;
- widget-тесты home/result/login на фейках;
- `flutter analyze` + `flutter test` в CI-джобе; эмулятор и устройство в CI не требуются.

## Этапы

0. Инструменты на сервере, скелет проекта, Clean-разметка, линты, пустой CI-джоб. Без фич.
1. Auth (dev-bearer + email/пароль), каталог, онлайн-диагностика, результат, экран модели.
2. История: серверная, удаление, feedback, quality flags и crop mismatch.
3. Офлайн-режим: TFLite-источник, локальная история, переключатель режимов, модели вне Git.
4. Погода и прогноз (после [WEATHER_RISK.md](WEATHER_RISK.md)): карточка на главной и в результате.
5. (отложено) OIDC-вход, iOS-сборка.

Этапы 0–4 — обязательный минимум. OIDC переносится осознанно: для Android-демо достаточно пароля
и dev-bearer, а реальный провайдер требует настройки, которую нельзя проверить локально.

## Удаление RN

Чек-лист паритета: вход, каталог, онлайн-диагностика, результат, история, удаление, экран модели,
quality flags, crop mismatch, ошибки сети/лимитов. После него: удалить `apps/mobile`, убрать mobile-скрипты
из `package.json`, обновить README/доки и CI. `packages/api-client` остаётся — им пользуются тесты и web.

## Риски

- **Размер APK**: 6 TFLite-моделей ≈ 36 МБ. Для диплома это приемлемо; отметить в отчёте.
  Альтернатива на будущее — догрузка моделей по требованию, но это противоречит офлайн-режиму.
- **Честность офлайн-моделей**: PlantVillage, лабораторные фото, reject-класса нет. Лечится текстами,
  бейджами и запретом диагностических формулировок в локальном режиме.
- **Расхождение каталогов**: 8 серверных культур против 6 локальных — интерфейс должен показывать,
  что доступно в выбранном режиме, а не молча прятать.
- **Сборка на сервере**: тяжёлый Gradle; следовать существующему memory-guard из `MOBILE_REPORT.md`.

## Открытые вопросы

1. Источник порогов погодного риска (см. WEATHER_RISK.md) — от этого зависит формулировка карточки.
2. Нужен ли cherry в локальном режиме, если на сервере его нет: оставить локально-только или убрать
   ради единого каталога. Предлагаю **оставить**, пометив «только локальная модель».
