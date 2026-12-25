# SiliconFans

A tiny, auditable fan control app for Apple Silicon Macs (M1–M5).

- Shows fan speeds and CPU/GPU temperatures.
- Pins all fans to a chosen speed, or hands control back to macOS.
- ~600 lines of Swift, no third-party dependencies, no network access, no background daemon.

Русская версия — ниже.

## Install

### Download

1. Get `SiliconFans-<version>.dmg` from [Releases](../../releases) and drag the app to Applications.
2. The app is not notarized by Apple, so on first launch macOS blocks it.
   Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
   Or run once: `xattr -dr com.apple.quarantine /Applications/SiliconFans.app`

Each release ships a `.sha256` file; check it with `shasum -a 256 SiliconFans-*.dmg`.

### Build from source

Requires macOS 14+, Apple Silicon and Xcode or the Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/<you>/SiliconFans.git
cd SiliconFans
make install     # builds and copies SiliconFans.app to /Applications
```

`make run` builds and opens the app, `make dmg` builds a disk image into `dist/`.
A locally built app is not quarantined, so Gatekeeper does not complain.

## How it works

Fans are controlled by the System Management Controller (SMC) through IOKit, the same way Stats and Macs Fan Control do it.

| Key | Meaning |
|---|---|
| `FNum` | number of fans |
| `F<n>Ac`, `F<n>Mn`, `F<n>Mx` | actual, minimum and maximum rpm |
| `F<n>Tg` | target rpm |
| `F<n>md` / `F<n>Md` | mode: 0 automatic, 1 manual |
| `Ftst` | on M1–M4 must be set to 1 before the mode can switch to manual |

Temperatures are averaged over SMC sensors `Tp*`/`Te*` (CPU) and `Tg*` (GPU); readings outside 10–130 °C are ignored.

### Security model

- The window app runs as your user and only **reads** the SMC.
- Writing to the SMC needs root. The app does not install a privileged helper; every change runs the bundled `fanctl` once through macOS's standard administrator password prompt.
- `fanctl` only touches fan keys, never sets a speed below the fan's minimum or above its maximum, and `fanctl auto` resets everything to automatic.
- Quitting the app returns fans to automatic. A reboot always does too.
- The SMC keeps its own thermal protection: even at the lowest speed macOS throttles the CPU instead of overheating.

### Command line

```sh
/Applications/SiliconFans.app/Contents/MacOS/fanctl status
sudo /Applications/SiliconFans.app/Contents/MacOS/fanctl set all 3500
sudo /Applications/SiliconFans.app/Contents/MacOS/fanctl auto
```

## Project layout

```text
Sources/SMCKit/       SMC access, fans, sensors
Sources/fanctl/       command-line tool, the only code that writes to the SMC
Sources/SiliconFans/  SwiftUI app
Resources/            Info.plist and translations (en, ru)
scripts/              app bundle, DMG and icon builders
```

## Releasing

Push a tag: `git tag v1.0.0 && git push origin v1.0.0`. GitHub Actions builds the DMG and attaches it to a new release.

## Credits

The SMC data layout and the `Ftst` unlock sequence are adapted from [Stats](https://github.com/exelban/stats) by Serhiy Mytrovtsiy (MIT).

## License

MIT, see [LICENSE](LICENSE).

---

## По-русски

Маленькое приложение для управления вентиляторами на Mac с Apple Silicon (M1–M5). Показывает обороты и температуры CPU/GPU, фиксирует обороты всех вентиляторов или возвращает управление macOS. Сторонних зависимостей и сетевых запросов нет, код можно прочитать целиком.

**Установка из релиза.** Скачайте `.dmg` в [Releases](../../releases) и перетащите приложение в «Программы». Приложение не нотаризовано Apple, поэтому при первом запуске откройте **Системные настройки → Конфиденциальность и безопасность** и нажмите **Открыть всё равно**.

**Сборка из исходников.** Нужны macOS 14+, Apple Silicon и Xcode или Command Line Tools: `make install`.

**Безопасность.** Окно приложения только читает данные. Изменение оборотов каждый раз запрашивает пароль администратора через стандартный диалог macOS. Ниже минимума и выше максимума обороты не выставляются. При выходе из приложения и после перезагрузки управление возвращается macOS.
