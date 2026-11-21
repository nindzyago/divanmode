# Decisions

Every decision with a real alternative, newest first: the owner's (design answers, chat, review
answers) and the agents' (calls made without asking). `K<n>` ids are permanent.

## K11 · 2026-11-21: Раскладка экрана и запоминание языка (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: Keyboard · Status: active · Reviewed: no
Source: design r1 E7

4 ряда + ряд «⇧ · 123 · РУС/ENG · пробел · ⌫ · ⏎»; режим 123 — цифры и знаки. Последний язык — необязательное поле `keyboard.lastLayout` в config.json.

## K10 · 2026-11-21: Левый стик двигает подсветку, правый и тачпад игнорируются (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: Keyboard · Status: active · Reviewed: no
Source: design r1 E6

Порог 0,5 и автоповтор как у крестовины. Home и паузы macOS закрывают клавиатуру.

## K9 · 2026-11-21: Символы через CGEvent с Unicode-строкой (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: Simulation · Status: active · Reviewed: no
Source: design r1 E5

Не зависит от раскладки macOS. Backspace, Enter, Tab, стрелки — обычные коды клавиш. `KeySimulating.typeText(_:)`.

## K8 · 2026-11-21: Окно — неактивирующая NSPanel поверх всего (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: App · Status: active · Reviewed: no
Source: design r1 E4

Не забирает фокус у приложения, куда печатаем; уровень statusBar, на всех рабочих столах и поверх полноэкранного; экран с курсором.

## K7 · 2026-11-21: Модель клавиатуры — чистый Swift в ядре (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: Keyboard · Status: active · Reviewed: no
Source: design r1 E3

Навигация, Shift, языки, автоповтор (400 → 90 мс) покрыты юнит-тестами без экрана; окно только рисует состояние.

## K6 · 2026-11-21: Перехват ввода в JoyMapService (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: Service · Status: active · Reviewed: no
Source: design r1 E2

Пока клавиатура открыта, события идут в модель; при открытии всё удерживаемое отпускается. Слой профиля не подошёл: не рисует окно и не двигает подсветку.

## K5 · 2026-11-21: Действие SystemAction.onScreenKeyboard (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: Profile format · Status: active · Reviewed: no
Source: design r1 E1

Новый случай в существующем перечислении; старые профили читаются как прежде.

## K4 · 2026-11-21: Текст уходит в приложение сразу, буква за буквой (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: owner · Area: Keyboard · Status: active · Reviewed: yes
Source: design r1 D4

Альтернатива — строка на клавиатуре и «Готово» — отклонена: пачка ломает терминалы и автодополнение.

## K3 · 2026-11-21: Русская и английская раскладки, переключение на самой клавиатуре (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: owner · Area: Keyboard · Status: active · Reviewed: yes
Source: design r1 D3

Клавиша РУС/ENG и нажатие левого стика; раскладку macOS не трогаем.

## K2 · 2026-11-21: Сетка клавиш как на PlayStation (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: owner · Area: Keyboard · Status: active · Reviewed: yes
Source: design r1 D2

Крестовина и левый стик двигают подсветку; ✕ нажать, □ стереть, △ пробел, ○ закрыть, L1/R1 курсор, L2 Shift, R2 Enter.

## K1 · 2026-11-21: Клавиатура вызывается кнопкой, в профиле TV — R3 (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: owner · Area: Keyboard · Status: active · Reviewed: yes
Source: design r1 D1

Отдельное действие «Экранная клавиатура», назначается на любую кнопку; та же кнопка закрывает. Автопоявление в текстовом поле отклонено как ненадёжное.
