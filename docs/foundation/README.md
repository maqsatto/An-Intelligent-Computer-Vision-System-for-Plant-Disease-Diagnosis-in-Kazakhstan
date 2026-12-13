# AgroVision: техническая основа

Технические материалы от 21 октября 2026: актуальные архитектура, решения, матрица приёмки, исследования и мобильные макеты. Исторические планы ML и каталог кандидатов явно отделены от текущего научного протокола и измеренного MVP. Примеры API и данные макетов синтетические.

Текущее состояние: [реализация](../development/IMPLEMENTATION.md), [данные и модель](../development/DATA_AND_MODEL.md), [Android](../development/MOBILE_REPORT.md). Исполняемый OpenAPI генерируется из Pydantic; этот проектный контракт не заменяет актуальную схему.

## Технические материалы

- [Архитектура](architecture/SYSTEM_DESIGN.md), [решения и альтернативы](architecture/DECISIONS.md), [схемы](architecture/diagrams/README.md).
- [Технические требования и методы проверки](planning/REQUIREMENTS_AND_TRACEABILITY.md): FR/NFR, сценарии, трассировка компонентов.
- [Проектный API-контракт](contracts/API_CONTRACT.md), [синтетические примеры](contracts/examples.json).
- [Политика данных](data/DATA_POLICY.md), [каталог источников](data/DATASET_CATALOG.md), [реестр кандидатов](data/datasets.csv).
- [Текущий научный протокол](../../ml/SCIENTIFIC_PROTOCOL.md), [конфигурация G0/C0/C1](../../ml/scientific_experiment_config.yaml), [допуск научных данных](../data/SCIENTIFIC_DATA_REQUIREMENTS.md).
- [Исторический план обучения и оценки](ml/TRAINING_AND_EVALUATION.md), [исходная конфигурация эксперимента](ml/baseline_config.yaml), [шаблон model card](templates/MODEL_CARD.md).
- [Обзор литературы](references/LITERATURE_REVIEW.md), [сравнение систем](references/EXISTING_SYSTEMS.md), [библиография](references/sources.bib).
- [Мобильный прототип](ux/MOBILE_PROTOTYPE.md), [предпросмотр](ux/MOBILE_PREVIEW.png), [основные экраны](ux/MOBILE_SCREENS.png).

## Ограничения и происхождение

Источники и предлагаемые протоколы сохраняют исходную дату и статус. Каталог найденных датасетов не доказывает допуск конкретных файлов; актуальный допуск и измерения фиксируются отдельно. План эксперимента, макет, синтетический пример и будущая проверка не являются измеренным результатом.

Текущая локальная research-модель всегда отказывается от диагностического заключения. Ее результаты не подтверждают точность в Казахстане. Production принимает только валидированный release и отклоняет synthetic/research bundles. Правила лицензирования, provenance, независимых split, калибровки, отказа и защиты пользовательских данных сохраняются.

Текущий клиент — Flutter (`apps/mobile_flutter`) с двумя режимами: серверный KZ-ансамбль и локальная TFLite-модель. Web и persistent offline queue в исходных документах описывают возможное продолжение и не входят в текущий online MVP. Настоящие изображения, веса, датасеты, секреты и результаты запусков не помещаются в Git.
