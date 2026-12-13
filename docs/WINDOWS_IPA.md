# Как получить IPA на Windows 10

Короткий ответ: **напрямую на Windows 10 собрать настоящий iOS IPA нельзя**. Нужен
macOS с Xcode и iOS SDK. WSL, Visual Studio и Windows-версия Swift не заменяют
Xcode: в них нет iOS SDK, UIKit/SwiftUI для iOS и инструментов подписи.

> **Актуальный путь для реального Telegram:** используйте два workflow:
> 1. **Build TDLib IPA** — собирает официальный TDLib v1.8.71 и загружает артефакт.
> 2. **Build Telegram IPA with credentials** — автоматически скачивает TDLib,
>    собирает приложение с `TDLIB_ENABLED=1` и загружает
>    `TGVisual-Telegram-unsigned-ipa`.
>
> Онбординг запросит `api_id`/`api_hash` при первом запуске. Старый workflow
> `Build unsigned IPA` создаёт **local-only** сборку без TDLib и для реального
> Telegram не подходит. Подробности: `REAL_TELEGRAM_BUILD.md`.

Есть три реальных пути.

---

## Вариант A. GitHub Actions → unsigned IPA → Sideloadly (бесплатно)

Это самый практичный путь без своего Mac. GitHub предоставляет macOS-runner с
Xcode. В проекте уже есть workflow:

`.github/workflows/ios-unsigned-ipa.yml`

### 1. Загрузите проект на GitHub

На Windows установите Git for Windows, создайте пустой репозиторий и выполните в
папке проекта:

```powershell
cd C:\Users\www\Documents\deepseek-harness\default-workspace\TGVisual
git init
git add .
git commit -m "TG VISUAL source"
git branch -M main
git remote add origin https://github.com/ВАШ_ЛОГИН/TGVisual.git
git push -u origin main
```

Если Git ещё не установлен: <https://git-scm.com/download/win>.

### 2. Запустите workflow

На GitHub:

1. Откройте репозиторий → **Actions**.
2. Слева выберите **Build unsigned IPA**.
3. Нажмите **Run workflow** → **Run workflow**.
4. Дождитесь завершения job `build-ipa`.
5. Внизу страницы job скачайте артефакт **TGVisual-unsigned-ipa**.
6. В архиве будет `TGVisual-unsigned.ipa`.

Workflow собирает Release без подписи:

```bash
xcodebuild ... CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

Затем упаковывает `.app` в `Payload/` и создаёт zip с расширением `.ipa`.

### 3. Важно про unsigned IPA

Такой IPA **не установится на обычный iPhone напрямую**. Его нужно переподписать
вашим Apple ID. На Windows это делают:

- **Sideloadly** — <https://sideloadly.io/>
- **AltStore** — <https://altstore.io/>

Sideloadly требует:

- iPhone, подключённый по USB;
- iTunes или Apple Devices из Microsoft Store (драйверы);
- бесплатный Apple ID (или платный Apple Developer);
- доверие компьютеру на iPhone;
- интернет.

Порядок:

1. Установите Sideloadly и iTunes/Apple Devices.
2. Подключите iPhone, нажмите «Trust».
3. Перетащите `TGVisual-unsigned.ipa` в Sideloadly.
4. Введите Apple ID.
5. Нажмите Start.
6. На iPhone: **Настройки → Основные → VPN и управление устройством** →
   доверьте сертификату разработчика.
7. Запустите приложение.

Ограничения бесплатного Apple ID:

- подпись живёт около 7 дней, потом приложение нужно переустанавливать;
- одновременно ограниченное число приложений и App IDs;
- приложение должно быть собрано с корректными entitlements; Sideloadly
  переподписывает его;
- это не App Store и не TestFlight.

### 4. TDLib в этом workflow

По умолчанию TDLib **не собран**. Полученный IPA запустится в Local Mode:
темы, Visual Engine, Demo Studio, архив и backup будут доступны, а Telegram-вход
покажет «TDLib is not linked».

Чтобы получить настоящий Telegram-клиент, нужно предварительно собрать TDLib
на macOS:

```bash
./Scripts/build_tdlib.sh
```

Затем добавить `Vendor/tdlib/libtdjson.xcframework` в target с **Embed & Sign** и
выставить `TDLIB_ENABLED = 1` в `Config/TDLib.xcconfig`. Это долгая сборка; её можно
делать на том же macOS-runner отдельным workflow, но GitHub Actions имеет лимит
времени, а официальная сборка TDLib может занять часы. Для первого IPA проще
собрать local-only версию.

---

## Вариант B. Арендовать Mac в облаке

Подойдут MacinCloud, MacStadium, Scaleway Mac, AWS EC2 Mac и аналоги.

1. Арендуйте macOS с установленным Xcode 16.
2. Загрузите туда папку `TGVisual` (или клонируйте репозиторий).
3. Выполните:

```bash
chmod +x Scripts/*.sh
cp Config/Local.xcconfig.example Config/Local.xcconfig
# при необходимости заполните Telegram API credentials
open TGVisual.xcodeproj
```

4. В Xcode выберите Team, подключите устройство или соберите unsigned app.
5. Для unsigned IPA:

```bash
xcodebuild \
  -project TGVisual.xcodeproj \
  -scheme TGVisual \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath Build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build

mkdir -p Build/Payload
cp -R Build/DerivedData/Build/Products/Release-iphoneos/TGVisual.app Build/Payload/
cd Build
zip -qry TGVisual-unsigned.ipa Payload
```

6. Скачайте `TGVisual-unsigned.ipa` на Windows.
7. Переподпишите через Sideloadly (см. вариант A).

Если нужен сразу подписанный IPA, на арендованном Mac нужны ваш сертификат,
provisioning profile и `TEAM_ID`:

```bash
TEAM_ID=ВАШ_TEAM_ID METHOD=development ./Scripts/export_ipa.sh
```

---

## Вариант C. Codemagic / Xcode Cloud

Это облачные CI с macOS. В них можно подключить репозиторий GitHub и собирать IPA
по workflow. Для подписи всё равно нужны Apple Developer credentials:

- `.p12` сертификат и пароль;
- `.mobileprovision`;
- `TEAM_ID`;
- bundle identifier;
- зарегистрированные устройства для development/Ad Hoc.

Без сертификата получится только unsigned IPA.

---

## Почему я не могу сделать IPA прямо сейчас

В этой среде:

- Windows 10;
- `xcodebuild`, `swift`, `xcrun` отсутствуют;
- нет macOS и iOS SDK;
- TDLib не собран;
- нет Apple-сертификата и профиля.

Поэтому любой файл `.ipa`, созданный здесь «вручную», был бы обычным zip-архивом без
скомпилированного iOS-кода и подписи. Он не установился бы на iPhone. Я не создаю
такой файл и не называю его IPA.

---

## Что проверить после получения IPA

Даже если CI собрал файл, это ещё не значит, что приложение полностью работает:

1. Установите его через Sideloadly на зарегистрированный iPhone.
2. Проверьте запуск и онбординг.
3. Проверьте темы, Demo Studio, экспорт PNG.
4. Для реального Telegram: соберите TDLib, включите `TDLIB_ENABLED=1`,
   пересоберите IPA.
5. Проверьте реальную авторизацию, чаты, отправку сообщений и вложения.
6. Запустите тесты на macOS-раннере (`./Scripts/run_tests.sh`).

Если GitHub Actions упадёт на компиляции, пришлите лог job — это будет первый
настоящий этап отладки проекта, который нельзя выполнить на Windows.
