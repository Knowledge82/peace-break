# Peace Break

Мобильная игра в духе «Brick Breaker» с регистрацией, магазином, инвентарём
и лидербордом. Групповой проект 42 Barcelona, ветка Mobile.

| | |
|---|---|
| **Команда** | Валера (клиент: Flutter, Flame, UI) · Izan (бэкенд: Supabase) |
| **Стек** | Flutter + Flame · Riverpod · go_router · Supabase (PostgreSQL + Auth) |
| **Платформа** | Android (телефон или эмулятор) |
| **Статус** | M0 — старт: документация, контракты, домен, фейковый бэкенд |

---

## Документация

| # | Документ | О чём |
|---|---|---|
| 01 | [Задача и с чего начать](docs/01-zadacha-i-start.md) | Требования с ID, non-goals, критерии успеха, открытые вопросы, спайки |
| 02 | [Архитектурные решения (ADR)](docs/02-adr.md) | Почему Flutter + Flame, почему Supabase, экономика на сервере, секреты |
| 03 | [Архитектура клиента](docs/03-arkhitektura.md) | Слои, папки, контракты, путь одной победы через весь код |
| 04 | [Правила игры и экономики](docs/04-pravila-igry.md) | Жизни, кирпичи, бонусы, очки, монеты, цены, формат уровней |
| 05 | [Роадмап и чек-лист защиты](docs/05-roadmap.md) | Этапы M0–M6, как работаем вдвоём, вопросы к защите |
| es | [Contrato del backend](docs/es/contrato-backend.md) | Для Izan: схема, RLS, функции RPC, seed, seguridad |

Порядок чтения для нового человека в команде: 01 → 04 → 03 → 02 → контракт.

---

## Структура

```
lib/
  main.dart            точка входа (пока — заглушка, проверяющая конфиг)
  core/env.dart        конфиг из --dart-define-from-file (ADR-007)
  domain/              модели, валидаторы, правила, формат уровня (чистый Dart)
  data/
    repositories.dart  интерфейсы для экранов + AppFailure
    fake/              бэкенд в памяти с 20 игроками (для разработки и тестов)
assets/stages/         10 уровней в JSON
test/                  тесты валидаторов, уровней и правил экономики
scripts/bootstrap.sh   генерирует android/ и ставит пакеты
```

Папки `features/`, `game/`, `data/supabase/` появятся на этапах M1–M2.

---

## Запуск

Нужен Flutter (на кампусе — в `~/goinfre`).

```bash
./scripts/bootstrap.sh                         # один раз: android/, пакеты, анализ, тесты
# заполнить env.json (он в .gitignore!)
flutter run --dart-define-from-file=env.json   # телефон по USB
flutter test                                   # тесты
flutter build apk --dart-define-from-file=env.json
```

`env.json`:

| Ключ | Значение |
|---|---|
| `BACKEND` | `fake` (по умолчанию) или `supabase` |
| `FAKE_PASSWORD` | пароль 20 игроков фейкового бэкенда |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | из Supabase → Project Settings → API |

---

## Правила репозитория

- **Никаких секретов в git.** Перед push в `main`: `gitleaks detect`. Ключ `service_role` не
  покидает машину того, кто запускает seed.
- Ветки `feat/…`, слияние через PR, каждый PR смотрит второй человек.
- В коммитах — ID требования: `feat(auth): R-AUTH-4 password checklist`.
- Правило меняется сначала в [docs/04](docs/04-pravila-igry.md), потом в коде и SQL.
