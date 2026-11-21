# Decisions

Every decision with a real alternative, newest first: the owner's (design answers, chat, review
answers) and the agents' (calls made without asking). `K<n>` ids are permanent.

## K18 · 2026-11-21: Клавиатура на долгом нажатии тачпада вместо R3 (on-screen-keyboard, change of D1 by the owner)

By: owner · Area: Keyboard · Status: active · Reviewed: yes
Source: chat, 2026-11-21

Владелец попросил вызывать клавиатуру долгим нажатием на тачпад. В профиле TV (пример и рабочий `~/.config/divanmode/profiles/TV.json`) R3 больше не вызывает клавиатуру; у «Touchpad Button» `longPressAction` = «Экранная клавиатура». Нажатие на тачпад при открытой клавиатуре её закрывает. Цена: короткий клик тачпадом теперь срабатывает при отпускании, а удержание тачпада дольше 450 мс (например, перетаскивание) открывает клавиатуру вместо перетаскивания. Тест `OnScreenKeyboardLongPressTests` зависит от незакоммиченной функции долгого нажатия и коммитится вместе с ней.

## K17 · 2026-11-21: Символы несут код своей физической клавиши (after verification)

By: agent · Area: Simulation · Status: active · Reviewed: no
Source: verifier OSK.1–3, замечание 4

Unicode-событие получает код той клавиши, на которой символ стоит в ЙЦУКЕН/QWERTY (й и q — код 12), и Shift для заглавных; знаки, которые на US-клавиатуре набираются с Shift (! ? : ( ) и др.), получают код той клавиши и Shift; без своей клавиши только ₽ (код 0). Приложения, читающие коды (браузерный KeyboardEvent.code, терминалы), видят правильную клавишу, остальные — текст.

## K16 · 2026-11-21: Какая кнопка закрывает клавиатуру (after verification)

By: agent · Area: Keyboard · Status: active · Reviewed: no
Source: verifier OSK.1–3, дефекты 1–6

Закрывает ○, клавиша «скрыть» и кнопка, которая открыла клавиатуру, если в момент открытия была зажата только она (обычное и долгое нажатие). Открыли аккордом, жестом тачпада, макросом или действием «при отпускании» — закрывают только ○ и «скрыть». Направления стиков и тачпада кнопками не считаются. Ещё: слои, чья кнопка-активатор была зажата при открытии и отпущена во время набора, выключаются при закрытии (включённые действием «слой вкл/выкл» остаются); лёгкое касание L2/R2 (до 0,5) не считается зажатой кнопкой; R2/L2 срабатывают выше 0,5 и отпускаются ниже 0,3; пауза отменяет ожидающее открытие; при каждом открытии строка набранного пуста и Shift выключен.

## K15 · 2026-11-21: Тесты запускаются без Xcode через Scripts/test-clt.sh (during OSK.1)

By: agent · Area: Tests · Status: active · Reviewed: no
Source: during OSK.1

На этом Маке только Command Line Tools: `swift test` не находит SDK, XCTest нет, так что тесты не запускались вообще. Сделан маленький заменитель XCTest (`Scripts/clt-xctest`) и скрипт, который генерирует main со всеми `func test…()`. Неудачная сборка тестов — ошибка, а не старый зелёный результат. На машине с Xcode по-прежнему работает `swift test`.

## K14 · 2026-11-21: Пробел и служебные клавиши — коды клавиш, символы — Unicode (during OSK.1)

By: agent · Area: Simulation · Status: active · Reviewed: no
Source: deviation from design on-screen-keyboard r1 (уточнение E5)

Пробел (49), ⌫ (51), Enter (36), ←/→ (123/124) идут обычными нажатиями: терминалы и поля ввода ждут именно их. Буквы, цифры и знаки — CGEvent с Unicode-строкой. Обычные коды для латиницы при совпадении раскладки (из рисков дизайна) не сделаны: Unicode-ввод работает и так; вернуться, если какое-то приложение его не примет.

## K13 · 2026-11-21: Перехват вынесен в KeyboardInputRouter (deviation from design on-screen-keyboard r1)

By: agent · Area: Service · Status: active · Reviewed: no
Source: deviation from design on-screen-keyboard r1 (E2)

Логика «кому отдать ввод» живёт в отдельном классе, которым владеет JoyMapService, а не внутри него: JoyMapService нельзя создать в тесте без GameController, а роутер — можно. Переключение откладывается на следующий проход главной очереди: действие приходит изнутри MappingEngine, и мгновенное отпускание оставило бы кнопку помеченной как удерживаемая (покрыто тестом повторного открытия).

## K12 · 2026-11-21: typeText в отдельном протоколе KeyboardOutput (deviation from design on-screen-keyboard r1)

By: agent · Area: Simulation · Status: active · Reviewed: no
Source: deviation from design on-screen-keyboard r1 (E5)

Дизайн добавлял `typeText` в `KeySimulating`; это сломало бы все существующие моки. `KeySimulator` реализует новый протокол `KeyboardOutput` (typeText + tapKey), клавиатура зависит только от него.

## K11 · 2026-11-21: Раскладка экрана и запоминание языка (on-screen-keyboard, design r1 sha256 ae0add3d8721, approved)

By: agent · Area: Keyboard · Status: active · Reviewed: no
Source: design r1 E7; deviation from design on-screen-keyboard r1 (как построено)

Как построено: цифры + ⌫ сверху, три ряда букв (⏎ в конце второго), нижний ряд «⇧ · 123 · РУС/ENG · пробел · скрыть». В дизайне ⌫ и ⏎ стояли в нижнем ряду: так они у тех же мест, что на обычной клавиатуре, а в нижнем ряду нужна клавиша «скрыть». Режим 123 — цифры и знаки. Последний язык — необязательное поле `keyboard.lastLayout` в config.json. Клавиши Tab нет (D2 её не просил).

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
