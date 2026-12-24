# Как добавить геймпад

Геймпад — это один JSON-файл в папке [`Controllers/`](../Controllers). Ни писать код, ни собирать
приложение не нужно. [In English](ADDING-A-GAMEPAD.md)

## 1. Получи заготовку

Подключи геймпад, открой DivanMode → **Настройки → Общие** и нажми **Создать** в строке **Файл
геймпада**. DivanMode запишет файл со всем, что сообщает геймпад, в `~/.config/divanmode/controllers/`
и покажет его в Finder.

Если кнопка серая, macOS не видит геймпад, и файл не поможет.

## 2. Заполни

```json
{
  "id": "xbox",
  "name": "Xbox Wireless Controller",
  "family": "xbox",
  "author": "твой-логин-на-github",
  "tested": true,
  "match": {
    "names": ["xbox"],
    "categories": ["Xbox One"]
  },
  "labels": {
    "Button A": "A",
    "Left Shoulder": "LB",
    "Button Menu": "Menu"
  }
}
```

| Поле | Что писать |
|---|---|
| `id` | Как имя файла без `.json`: строчные латинские буквы, цифры, дефисы |
| `name` | Название, которое покажет приложение |
| `family` | `xbox`, `dualSense`, `dualShock`, `nintendoPro` или `generic`. Профиль можно ограничить семейством |
| `author` | Твой логин на GitHub |
| `tested` | `true`, если каждая кнопка проверена на настоящем геймпаде |
| `match.names` | Части имени, которое сообщает геймпад, регистр не важен. Побеждает самое длинное совпадение |
| `match.categories` | Необязательно: категория, которую сообщает macOS (в заготовке она в `notes`) |
| `labels` | Что написано на кнопках, до 12 символов. Без подписи берётся название как у PlayStation |
| `rename` | Необязательно, см. ниже |
| `notes` | Необязательно: что стоит знать другим |

**Кнопки, которым можно дать подпись:** `Button A`, `Button B`, `Button X`, `Button Y`, `Left Shoulder`,
`Right Shoulder`, `Left Trigger`, `Right Trigger`, `Left Thumbstick Button`, `Right Thumbstick Button`,
`Button Menu`, `Button Options`, `Button Home`, `Button Share`, `Touchpad Button`, `Paddle 1` … `Paddle 4`.

**`rename`** нужен, если кнопки приходят перепутанными или под странными именами: слева имя от macOS,
справа то, которое должен видеть DivanMode. Если перепутаны A и B:

```json
"rename": { "Button A": "Button B", "Button B": "Button A" }
```

## 3. Проверь

Перезапусти DivanMode: он прочитает файл из `~/.config/divanmode/controllers/`, и этот файл важнее
встроенного с тем же `id`. Проверь, что:

- **Настройки → Обзор** показывают название геймпада и подсвечивают ту кнопку, которую ты нажал;
- **Настройки → Кнопки** показывают твои подписи.

## 4. Пришли

На GitHub открой папку [`Controllers/`](../Controllers), нажми **Add file → Upload files**, перетащи файл
и выбери **Propose changes**. Форк и pull request GitHub сделает сам.

На pull request запустится проверка и напишет, если что-то не так. Запустить её у себя:

```bash
python3 Scripts/check-configs.py
```

После принятия геймпад попадёт в следующую версию.

## Поделиться профилем

Что кнопки *делают*, описывает профиль, а не файл геймпада. Удачный профиль можно так же добавить в
[`Examples/profiles/`](../Examples/profiles); твои лежат в `~/.config/divanmode/profiles/`. Профили с
действием `shell` не принимаются: они запускают программы на чужих компьютерах.
