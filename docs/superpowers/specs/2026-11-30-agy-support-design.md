# Дизайн: поддержка Antigravity (`agy`) в `session-relay`

**Дата:** 2026-11-30
**Размер:** небольшое изменение (короткий дизайн-док)

## Намерение и зачем

Пользователь работает с `session-relay` в Antigravity CLI (`agy`) и хочет, чтобы плагин нативно ставился в `agy` и без трения запускал основные команды переноса и паузы сессии (`transfer-session`, `exec-plan-fresh-session`, `continue-plan-fresh-session`, `pause-after-current-task`). Команда `/session-relay:do-plan` на практике почти не используется, поэтому полноценная автопауза по контексту в `agy` не требуется.

## Цели, не-цели и анти-цели

- **Цели:**
  - Нативная загрузка и установка плагина в `agy` (`agy plugin validate` без ошибок, установка через `agy plugin install <dir|repo>` или `~/.gemini/config/plugins/`).
  - Корректная работа 4 основных скиллов в `agy` через `/session-relay:<skill>`: `transfer-session`, `exec-plan-fresh-session`, `continue-plan-fresh-session`, `pause-after-current-task`.
  - Явная и понятная диагностика при вызове `/session-relay:do-plan` в `agy` вместо общего сообщения «нужен Claude Code или Grok».
  - Актуальная документация (`README.md`, `AGENTS.md`) и автотесты.
- **Не-цели:**
  - Автопауза по контексту для `/session-relay:do-plan` в `agy` (ни через хуки, ни через парсинг `transcript.jsonl`).
  - Автоматическое создание новой сессии через `agy` `ConversationService` — сохраняем ручной handoff через файл в `docs/` и вывод пути.
  - Изменение поведения в Claude Code, Grok и Codex.
- **Анти-цели:**
  - Не вешать фоновые хуки на каждый вызов модели/инструмента в `agy` и не допускать автоматической конвертации клаудовского `hooks/hooks.json` (`check-context-size.sh`) при установке в `agy`.
  - Не менять версию в `.claude-plugin/plugin.json` и `.codex-plugin/plugin.json` на feature-ветке (и не трогать `~/.config/session-relay/config.yaml`).

## Ограничения

- В `agy` нативные плагины объявляются через `.antigravity-plugin/plugin.json` (рекомендуемый путь для multi-tool репозиториев, где уже есть `.claude-plugin/plugin.json` и `.codex-plugin/plugin.json`). При наличии `.antigravity-plugin/plugin.json` `agy` не запускает конвертацию Claude-расширения и не подтягивает `hooks/hooks.json`.
- В `agy` нет инструментов `Skill` и `TodoWrite`: скилл активируется через slash-команду или чтение `SKILL.md`, прогресс ведётся через `update_steps` / task artifact и SDD-ledger (`progress.md`).
- Релизный процесс из `AGENTS.md`: версии всех манифестов должны совпадать (`0.17.0` на этой ветке; бамп — только в отдельном `chore(release)` коммите на `master`).
- В стандартном `agy`-окружении тесты `test-do-plan.sh` могут запускаться прямо из сессии `agy`, где заданы `ANTIGRAVITY_AGENT` и `ANTIGRAVITY_CONVERSATION_ID`.

## Рассмотренные подходы

1. **Вариант 1 (выбран): нативный плагин без хуков + явный отказ в `/do-plan`.**
   - Добавляем `.antigravity-plugin/plugin.json` (без корневого `hooks.json`), адаптируем формулировки основных скиллов под `agy`, добавляем в `do-plan` понятный отказ для `agy`, обновляем документацию и тесты.
   - *Компромисс:* `/do-plan` в `agy` не работает, зато ноль фоновых хуков, ноль зависимости от внутреннего формата `transcript.jsonl`, работает в стандартном sandbox без доп. настроек.
2. **Вариант 2 (отклонён): то же + лёгкий `do-plan` через опрос `transcript.jsonl` на чекпоинтах.**
   - Чтение `input_tokens + cache_read_tokens` последнего `PLANNER_RESPONSE` между задачами и наследование модели (`Model: "inherit"`).
   - *Почему отклонён:* в стандартном sandbox недоступен `~/.config/session-relay/config.yaml`, в транскрипте нет размера окна модели, плюс появляется хрупкая зависимость от нестабильного формата `transcript.jsonl` ради команды, которой пользователь почти не пользуется.
3. **Отброшено заранее: полноценный `PreInvocation`-хук в стиле Codex.**
   - Несоразмерная сложность и накладные расходы хука на каждый вызов модели для неиспользуемого сценария.

## Принятые решения

1. **Манифест Antigravity:** создать `.antigravity-plugin/plugin.json` со схемой `https://antigravity.google/schemas/v1/plugin.json`, `name: "session-relay"`, `displayName: "Session Relay"`, `version: "0.17.0"`, метаданными как в `.claude-plugin/plugin.json`. Корневой `hooks.json` **не** создавать.
2. **Основные 4 скилла:**
   - `skills/transfer-session/SKILL.md` и `skills/exec-plan-fresh-session/SKILL.md` — оставить поведение без изменений (уже совместимы с `agy`).
   - `skills/continue-plan-fresh-session/SKILL.md` — обобщить Step 1 за пределы Codex: на хостах без `TodoWrite` (включая Codex и `agy`) читать трекер задач хоста (`update_steps` / task artifact) и persisted progress/SDD ledger, чтобы новая сессия пропускала завершённые задачи.
   - `skills/pause-after-current-task/SKILL.md` — явно включить `agy` (Antigravity) в заметку для хостов без `Skill` / `TodoWrite`, не привязывая закрытие задачи исключительно к `TodoWrite`, и не конфликтовать с объединённым task-reviewer (spec + code quality) в актуальном `superpowers`.
3. **Поведение `/session-relay:do-plan` в `agy`:**
   - В `skills/do-plan/SKILL.md` (вводный список хостов + Step 1) явно распознавать `ANTIGRAVITY_AGENT` / `ANTIGRAVITY_CONVERSATION_ID`: завершать Step 1 с кодом `1` и сообщением с фразой `do-plan здесь не поддерживается`, объясняя, что автопауза по контексту в `agy` не реализована, и подсказывая использовать `/superpowers:subagent-driven-development` вместе с `/session-relay:pause-after-current-task`.
   - Поведение Claude Code, Grok и Codex не менять.
4. **Документация:**
   - В `README.md` добавить `agy` (Antigravity) в описание поддерживаемых хостов, раздел `Install` (`agy plugin install`) и краткую пометку, что `/session-relay:do-plan` в `agy` не поддерживается (основные 4 скилла работают).
   - В `AGENTS.md` добавить инструкции загрузки рабочего дерева в `agy` и упомянуть `.antigravity-plugin/plugin.json` в правиле релиза (все три манифеста бампаются вместе).
5. **Тесты:**
   - В `tests/test-do-plan.sh`: очищать `ANTIGRAVITY_AGENT` и `ANTIGRAVITY_CONVERSATION_ID` в проверке «голого терминала» и добавить отдельный тест явного отказа для `agy`.
   - Добавить тест проверки `.antigravity-plugin/plugin.json` (валидный JSON, совпадение имени/версии со всеми манифестами, отсутствие корневого `hooks.json`, и запуск `agy plugin validate .` когда `agy` установлен в окружении).

## На усмотрение исполнителя

- Точные формулировки текста в `SKILL.md`, `README.md` и `AGENTS.md` (в стиле остального репозитория).
- Выбор, добавлять ли проверки `agy`-манифеста в отдельный `tests/test-agy-plugin.sh` (подхватывается циклом `for f in tests/test-*.sh`) или в существующий тест.
- Проверка на живом `agy plugin validate .` того, какие multi-tool предупреждения (warnings) ожидаемы, и гарантированное отсутствие ошибок (`errors: 0`).
