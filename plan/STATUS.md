# STATUS

Проект пока не переведён на CraftSpec целиком (нет `AGENTS.md`). Ведутся только дизайны.

## Designs

| Task | Revision | Status | Link |
|---|---|---|---|
| on-screen-keyboard | r1 | approved 2026-11-21 r1 | https://claude.ai/artifact/1Ztr63Hg8zrXPEs6rG3ecu · `plan/designs/on-screen-keyboard.md` |

## Tasks

- [x] OSK.1 Модель клавиатуры, действие и перехват ввода в ядре
- [x] OSK.2 Панель внизу экрана и её вид — снимки отрендерены при 1024 точках (светлая и тёмная тема); фокус в TextEdit живьём не проверен
- [ ] OSK.3 Связка, карточка в выборе действия, R3 в профиле TV, README — код в 98242a1, исправления после проверки в 7be0577; ждёт живой проверки с геймпадом

## Blockers

- OSK.3: живой прогон на ТВ с DualShock 4 (сценарии §5 дизайна) — может сделать только владелец.
