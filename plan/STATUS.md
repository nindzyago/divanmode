# STATUS

Проект пока не переведён на CraftSpec целиком (нет `AGENTS.md`). Ведутся только дизайны.

## Designs

| Task | Revision | Status | Link |
|---|---|---|---|
| on-screen-keyboard | r1 | approved 2026-11-21 r1 | https://claude.ai/artifact/1Ztr63Hg8zrXPEs6rG3ecu · `plan/designs/on-screen-keyboard.md` |

## Tasks

- [ ] OSK.1 Модель клавиатуры, действие и перехват ввода в ядре
- [ ] OSK.2 Панель внизу экрана и её вид
- [ ] OSK.3 Связка, карточка в выборе действия, R3 в профиле TV, README

## Blockers

- OSK.3 правит `ActionPickerSheet.swift` и `AppViewModel.swift`, где лежат незакоммиченные правки ветки `system-actions-and-cursor-fixes`: нужен их коммит.
