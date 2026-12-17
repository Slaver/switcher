# Switcher — подробное описание

Switcher — утилита для панели меню macOS (menu bar), заменяющая подмножество
функций Caramba / Punto Switcher и Teximo. Написана на Swift, использует только
фреймворки Apple, целевая система — macOS Tahoe (26).

---

## 1. Что умеет

1. **Циклическое переключение раскладок клавиатуры** по заданной горячей клавише
   (A → B → C → A, без «прыжков» назад).
2. **Конвертация только что набранного текста** — берёт последние набранные
   символы и перепечатывает их в другой раскладке (например, `зшяяф` → `pizza`).
3. **Конвертация выделенного текста** — переводит выделение из текущей раскладки
   в другую.
4. **Смена регистра выделенного текста** — преобразование регистра (например,
   строчные ↔ заглавные) без замены раскладки.
5. **Настраиваемые глобальные горячие клавиши** — можно перезаписать любую из
   трёх команд через окно настроек.
6. **Автозапуск при входе в систему**.
7. **Локализация** — английский, русский, белорусский.

### Меню в строке состояния

Кликом по иконке клавиатуры открывается меню:

- Switch Layout — переключить раскладку
- Convert Selected Text — конвертировать выделенный текст
- Change Selection Case — сменить регистр выделения
- Settings… (⌘,) — открыть настройки
- Quit (⌘Q) — выйти

### Окно настроек

Окно состоит из двух вкладок:

- **Настройки** — горячие клавиши (с записью) и автозапуск.
- **Диагностика** — состояние разрешений (Input Monitoring, Accessibility),
  активность горячих клавиш, список включённых раскладок клавиатуры и кнопка
  «Обновить».

---

## 2. Горячие клавиши по умолчанию

| Команда | Клавиша | Тип |
| --- | --- | --- |
| Переключение раскладки | `Control + Shift` | аккорд модификаторов |
| Конвертация текста | двойное быстрое нажатие `Shift` (удержание ≤ 220 мс, пауза ≤ 250 мс) | последовательность |
| Смена регистра выделения | `Shift + Fn` | аккорд модификаторов |

Запись новых клавиш: в настройках нажать **Record**, затем удерживать два и более
модификатора (аккорд) или дважды быстро нажать один модификатор (последовательность).
Отмена — `Esc`.

---

## 3. Как это работает

### 3.1. Переключение раскладок

Используется Text Input Source Services (Carbon/TIS):

- `TISCreateInputSourceList` — список включённых раскладок;
- `TISCopyCurrentKeyboardInputSource` — текущая раскладка;
- `TISSelectInputSource` — выбор следующей.

Порядок — тот, что задан в Системных настройках (пользовательский порядок
источников ввода). Неподдерживаемые IME-источники (например, сложные методы
ввода) детектируются и сообщаются, а не «ломаются» молча.

### 3.2. Глобальные горячие клавиши

Устанавливается глобальный **event tap** (`CGEvent.tapCreate` с
`.cgSessionEventTap` / `.headInsertEventTap` / `.listenOnly`). Он получает события
`keyDown`, `keyUp` и `flagsChanged` по всей системе, не мешая набранному тексту
проходить в приложение (режим только-наблюдение).

Распознавание аккордов и последовательностей выполняет
`HotkeyRecognizer`/`HotkeyRecorder` в чистом доменном слое. Обратный вызов event
tap **не** выполняет тяжёлой работы — он только кладёт минимальные данные события
в кольцевой буфер и немедленно возвращается (требование macOS).

### 3.3. Конвертация только что набранного текста

1. `KeystrokeBuffer` накапливает последние физические нажатия клавиш.
2. `Backspace` выталкивает последний символ из буфера; пауза дольше 2 секунд,
   `Return`, навигационные клавиши (стрелки, Home/End, Tab, Esc и т. п.),
   сочетания с `⌘`/`⌃`/`fn`, клики мышью, смена окна/поля ввода/пространства
   (Spaces)/приложения и ручная смена раскладки очищают буфер — чтобы текст из
   другого окна или поля не подмешивался в конвертацию.
3. При срабатывании горячей клавиши физические коды переводятся через
   `UCKeyTranslate` с `kTISPropertyUnicodeKeyLayoutData` целевой раскладки.
4. Замена выполняется синтетически: удаление набранных символов (`Backspace × N`)
   и ввод исправленного текста через Unicode `CGEvent` (без использования буфера
   обмена и независимо от активной раскладки).

### 3.4. Конвертация / смена регистра выделенного текста

1. В нативных контролах (например, адресная строка, Notes, TextEdit) сначала
   пробуется прямой путь через **Accessibility** (`AXUIElement`): чтение и
   запись `kAXSelectedTextAttribute`.
2. В веб-полях (`<input>`, `<textarea>`, `contenteditable` внутри `AXWebArea`)
   и редакторах без записи AX срабатывает путь через буфер обмена с
   предварительным ожиданием отпускания физических модификаторов:
   `AXPress` на `Edit → Copy` (с фолбэком на синтетический `⌘C`) → чтение
   текста из `NSPasteboard` → преобразование → `AXPress` на `Edit → Paste`
   (с фолбэком на ввод Unicode-событий).
3. При вызове из меню приложение ждёт ~250 мс, чтобы меню строки состояния
   закрылось и целевое приложение вернуло фокус.

### 3.5. Сохранение буфера обмена

Любая операция, использующая буфер обмена, **полностью сохраняет его и
восстанавливает**: `PasteboardSnapshot` копирует сырые `Data` для каждого типа
элемента и после операции создаёт новые `NSPasteboardItem` через `setData`.
Это сохраняет и текст, и картинки, и форматированные данные, и не вызывает
исключений `writeObjects:`.

### 3.6. Защита от рекурсии

Синтетические события, которые программа отправляет сама, помечаются тегом в поле
`eventSourceUserData` (`0x5357_4954` — «SWIT»). Event tap игнорирует события с этим
тегом, поэтому программа не реагирует на собственные нажатия.

### 3.7. Secure Input — отказ без последствий

Если какое-то приложение включило **Secure Input** (например, поле ввода пароля),
все операции конвертации и замены текста **завершаются отказом без каких-либо
изменений** (fail-closed): ничего не удаляется и не вставляется, воспроизводится
короткий звуковой сигнал.

---

## 4. Архитектура

Проект — SwiftPM-пакет (`swift-tools-version: 6.2`) с несколькими модулями,
чтобы отделить чистую доменную логику от системных фреймворков.

### Модули

| Модуль | Назначение | Системные фреймворки |
| --- | --- | --- |
| `SwitcherCore` | Чистая доменная логика: горячие клавиши, распознавание, буфер нажатий, конвертация, регистр, настройки | только Foundation (запрещены AppKit/Carbon/ApplicationServices) |
| `SwitcherInputSources` | Перечисление/выбор раскладок, перевод физических кодов через `UCKeyTranslate` | Carbon, Text Input Source Services |
| `SwitcherEventTap` | Глобальный event tap, кольцевой буфер событий, маппинг флагов | CoreGraphics |
| `SwitcherAccessibility` | Accessibility (AX), разрешения Input Monitoring/Accessibility, Secure Input, снапшот буфера обмена | ApplicationServices, AppKit, Carbon |
| `SwitcherApp` | Приложение: menu bar, меню, настройки, онбординг, синтетическая вставка | AppKit, SwiftUI, ServiceManagement |

### Ключевые файлы

- `Sources/SwitcherCore/Hotkey.swift` — типы `Hotkey`, `HotkeySettings`, отображение
  модификаторов (⌃⌥⇧⌘fn).
- `Sources/SwitcherCore/HotkeyRecognizer.swift` — распознавание аккордов/последовательностей.
- `Sources/SwitcherCore/HotkeyRecorder.swift` — конечный автомат записи новых клавиш.
- `Sources/SwitcherCore/KeystrokeBuffer.swift` — буфер последних нажатий.
- `Sources/SwitcherCore/LayoutTextConverter.swift`, `LetterCaseTransformer.swift` — конвертация.
- `Sources/SwitcherCore/SettingsStore.swift`, `AppSettings.swift` — хранение и валидация настроек.
- `Sources/SwitcherApp/CommandCenter.swift` — единая точка выполнения команд.
- `Sources/SwitcherApp/SyntheticTextInserter.swift` — синтетическая вставка/замена.
- `Sources/SwitcherApp/AppDelegate.swift` — статус-бар, меню, управление окнами.
- `Sources/SwitcherApp/SettingsView.swift` — окно настроек (две вкладки).
- `Sources/SwitcherApp/OnboardingView.swift` — первый запуск / выдача разрешений.

### Правило чистоты домена

`SwitcherCore` не должен импортировать AppKit, Carbon или ApplicationServices —
это проверяется и тестируется отдельно. Вся системная интеграция вынесена в
адаптерные модули, поэтому доменную логику можно тестировать без GUI и прав.

---

## 5. Структура проекта

```
Switcher/
├── Package.swift                  # описание SwiftPM-пакета
├── README.md                      # краткая справка (англ.)
├── CHANGELOG.md                   # история релизов
├── docs/
│   ├── DESCRIPTION.md             # этот документ
│   ├── INSTALL.md                 # установка готовой сборки
│   └── plans/
│       └── 01-macos-switcher-mvp.md # поэтапный план (Phases 0–6)
├── Sources/
│   ├── SwitcherCore/              # чистая доменная логика
│   ├── SwitcherInputSources/      # Carbon/TIS-адаптер
│   ├── SwitcherEventTap/          # глобальный event tap
│   ├── SwitcherAccessibility/     # AX, меню Copy/Paste, фокус и разрешения
│   └── SwitcherApp/               # само приложение
├── Tests/
│   ├── SwitcherCoreTests/
│   ├── SwitcherInputSourcesTests/
│   ├── SwitcherEventTapTests/
│   └── SwitcherAccessibilityTests/
├── scripts/
│   ├── build-app.sh               # сборка .app + подпись + (опц.) нотаризация
│   └── make-icon.swift            # генерация иконки
└── Packaging/
    ├── Info.plist                 # LSUIElement=true, bundle id, локализации
    ├── Switcher.entitlements      # пустой словарь (без sandbox)
    ├── AppIcon.icns               # иконка приложения
    ├── Switcher.iconset/          # исходные размеры иконки
    └── Localizations/
        ├── ru.lproj/Localizable.strings
        └── be.lproj/Localizable.strings
```

Каталоги `.build/` и `dist/` — генерируемые (сборка и готовое `.app`).

---

## 6. Сборка и тесты

Требуется полная установка Xcode, чей Swift-тулчейн соответствует SDK Tahoe:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

Тесты в Debug и Release (обе конфигурации должны быть зелёными):

```sh
swift test
swift test -c release
```

---

## 7. Упаковка и подпись

`scripts/build-app.sh` собирает release-версию, собирает `.app` (Info.plist,
иконка, локализации, entitlements), подписывает с hardened runtime и проверяет
подпись:

```sh
./scripts/build-app.sh          # подпись по умолчанию
./scripts/build-app.sh --notarize  # + нотаризация (нужны креды)
```

### Подпись по умолчанию

Скрипт сам выбирает identity:

1. Если задана переменная `SWITCHER_IDENTITY` — используется она.
2. Иначе, если в связке ключей есть **«Switcher Dev»** — используется он.
3. Иначе, если в связке ключей есть сертификат **«Apple Development»** — используется он.
4. Иначе — ad-hoc подпись `-`.

**«Switcher Dev»** — самоподписанный сертификат для локального использования.
Он нужен, чтобы подпись (а значит, и выданные разрешения) была стабильной: при
ad-hoc подписи `CDHash` меняется с каждой сборкой, и macOS сбрасывает разрешения
Input Monitoring/Accessibility.

Создать его можно вручную (Связка ключей → Ассистент сертификатов → «Создать
сертификат», тип «Подписывание кода»), либо командной строкой:

```sh
openssl req -new -x509 -newkey rsa:2048 -nodes \
  -keyout key.pem -out cert.pem -days 3650 -subj "/CN=Switcher Dev" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=codeSigning"

openssl pkcs12 -export -out cert.p12 -inkey key.pem -in cert.pem \
  -passout pass:switcher -name "Switcher Dev"

security import cert.p12 -k ~/Library/Keychains/login.keychain-db \
  -P switcher -T /usr/bin/codesign -T /usr/bin/security

security find-certificate -a -c "Switcher Dev" -p \
  ~/Library/Keychains/login.keychain-db > cert.pem

security add-trusted-cert -d -r trustRoot -p codeSign \
  -k ~/Library/Keychains/login.keychain-db cert.pem
```

После этого `security find-identity -v -p codesigning` показывает
`"Switcher Dev"`, и права перестают сбрасываться между пересборками.

### Нотаризация и Developer ID

Для распространения приложения **вне** своей машины нужны:

- Платная подписка [Apple Developer Program](https://developer.apple.com) ($99/год);
- сертификат **Developer ID Application**;
- для скрипта — `SWITCHER_NOTARY_PROFILE` (профиль `notarytool` в связке ключей).

```sh
SWITCHER_IDENTITY="Developer ID Application: Имя (TEAMID)" \
  SWITCHER_NOTARY_PROFILE="MyProfile" \
  SWITCHER_TEAM_ID="TEAMID" \
  ./scripts/build-app.sh --notarize
```

Для «программа только мне» Developer ID и нотаризация **не обязательны**.

---

## 8. Разрешения

Switcher запрашивает два разрешения (оба — на экране первого запуска):

- **Input Monitoring** — глобальные горячие клавиши получают события клавиатуры
  (`CGPreflightListenEventAccess` / `CGRequestListenEventAccess`).
- **Accessibility** — замена выделенного/набранного текста в активном приложении
  (`AXIsProcessTrustedWithOptions`).

Кнопки онбординга (и «Включить» в Диагностике) открывают нужные панели Системных
настроек. Состояние разрешений отображается во вкладке «Диагностика».

> После смены identity (например, после перехода с ad-hoc на «Switcher Dev»)
> разрешения нужно выдать заново один раз — macOS считает это новым приложением.

---

## 9. Автозапуск

Для корректной работы автозапуска приложение должно лежать в `/Applications`
(или `~/Applications`) и быть подписанным:

```sh
rm -rf /Applications/Switcher.app && cp -R dist/Switcher.app /Applications/
open /Applications/Switcher.app
```

Затем включите «Launch at login» в настройках. Если `SMAppService` откажется
регистрировать самоподписанный login item, тот же результат даёт ручное добавление:
**Системные настройки → Основные → Объекты входа → «+»**.

---

## 10. Локализация

- Английский — через `defaultValue` в исходниках (фолбэк).
- Русский и белорусский — файлы `Packaging/Localizations/{ru,be}.lproj/Localizable.strings`.

Ключи добавляются в оба файла синхронно; валидация — `plutil -lint`.

---

## 11. План и статус разработки

Поэтапный план — [`docs/plans/01-macos-switcher-mvp.md`](plans/01-macos-switcher-mvp.md):

- **Phase 0** — граница допустимых API.
- **Phase 1** — чистое доменное ядро (цикл, горячие клавиши, буфер, регистр).
- **Phase 2** — источники ввода и перевод физических кодов.
- **Phase 3** — event tap, горячие клавиши, буфер недавнего ввода.
- **Phase 4** — замена выделенного и только что набранного текста.
- **Phase 5** — приложение меню-бара и настройки.
- **Phase 6** — упаковка и финальная проверка.

### Известные ограничения MVP

- Произвольные методы ввода (IME) и защищённые поля ввода — вне MVP.
- Переупорядочивание раскладок из приложения пока не реализовано: цикл идёт в
  порядке, заданном в Системных настройках.
- Матрица совместимости по приложениям (TextEdit, Safari, Notes, Xcode, Terminal,
  Chromium) проверяется вручную.
