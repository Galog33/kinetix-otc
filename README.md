<h1>
  <img src="data/images/clienticon.png" width="32" alt=""/>
  OTClient - Redemption
</h1>

Alternative Tibia client for OTServ, with game windows redesigned for the official client **15.40**.

| | |
|---|---|
| **Game Version** | 15.40, and only that (single-version client) |
| **Server** | [Canary](https://github.com/opentibiabr/canary) on protocol 15.40 |
| **Engine** | C++20 in `src/` |
| **Interface** | Lua, OTUI, and HTML/CSS in `modules/` and `mods/` |
| **Base** | Fork of [opentibiabr/otclient](https://github.com/opentibiabr/otclient) |
| **Maintenance** | Lucas Giovanni ([@lucasgiovannibr](https://github.com/lucasgiovannibr)) |

<p>
  <img src="site/capturas/login/personagens.png" height="300" alt="Select Character window"/>
  <img src="site/capturas/forge/fusao.png" height="300" alt="Exaltation Forge, Fusion tab"/>
</p>

Screenshots taken by the offline test suite.

## Independent fork

This repository is the online source code backup for our independent Kinetix development. The default development branch is `client-main`, the local remote for this fork is `online-source-code-backup-client`, and the original project by [Lucas Giovanni](https://github.com/lucasgiovannibr/kinetix-otc) is available as `upstream`.

```sh
git clone --branch client-main --origin online-source-code-backup-client https://github.com/Galog33/kinetix-otc.git
cd kinetix-otc
git remote add upstream https://github.com/lucasgiovannibr/kinetix-otc.git
```

We develop locally and publish explicit source code checkpoints with `git push online-source-code-backup-client client-main`. Upstream updates are integrated deliberately. The existing `main` branch preserves a separate upstream snapshot.

## Table of contents

- [Independent fork](#independent-fork)
- [Project Site](#project-website)
- [What This Fork Has](#what-this-fork-includes)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Compilation](#building)
- [Testing and CI](#tests-and-ci)
- [Project Structure](#project-structure)
- [Contributing](#contributing)
- [Credits and License](#credits-and-license)

## Project website

**[English project documentation](site/index.html)** · [Original upstream website](https://lucasgiovannibr.github.io/kinetix-otc/)

A page for each game system, in player language: how to use it, what is implemented, what is remaining, and what is still different from the official version. The [What remains](site/falta.html) page gathers all pending items.

The English pages are in `site/`. To read offline, open `site/index.html` in your browser.

## What this fork includes

### Single version

The client supports **only version 15.40**. There is no version selector, and new code does not carry version conditions. The version is at `FIXED_CLIENT_VERSION`, in [modules/gamelib/game.lua](modules/gamelib/game.lua).

### Redesigned or reviewed screens

| Area | What is there |
|---|---|
| Login and account | Login, two-factor authentication, Start Your Journey (create account), Select Character, Create a new Character, wait queue |
| Main screen | Customizable status bar, action bars with multi-action, right panel (minimap, health/mana, inventory), lag and FPS over the map |
| Chat and NPC | Tabs, context menus, Open Channel, Ignore List and Whitelist, NPC conversation window |
| Character | Skills, Customise Character (with presets), Spell List, VIP, Weapon Proficiency, Wheel of Destiny |
| Combat | Battle List, Party List, Analyser with Boss Cooldowns, boss difficulty, magic aim |
| Items and commerce | Containers (with sorting), Search Locker, Stash, Manage Containers, Store with Cosmetic Tokens, Market, inspect |
| Systems | Cyclopedia, Prey, Task Board, Exaltation Forge, Imbuements, Daily Reward, birthday calendar, Blessings, Quest Log, Highscores, Social |

The status of each system, including what is not yet functional, is on the [project site](#project-website).

### How screens are verified

- **Packets** compared byte-by-byte with the official client 15.40. An assumed field is marked with the `ASSUMED(15.40)` marker in the code.
- **Images** taken from official client resources, never cropped from screenshots.
- **Game rules** from tibia.com, TibiaWiki, and the official client. Private server data does not count as a rule.
- **Design system**: tokens in `data/styles/0-tokens.otui` and components `Tibia*` in `data/styles/components/`, reused by all windows.

### Engine resources

- Independent Lua modules, reloadable without recompiling
- Interface in OTUI (syntax similar to CSS) or in HTML/CSS
- Rendering in multiple threads, with OpenGL and DirectX build option on Windows
- Shaders, particles, attached effects (aura, wings) and sound
- HTTP, HTTPS and WebSocket
- Lua terminal in-game and interface in multiple languages (de, en, es, pl, pt, sv)
- Ports for Android and browser (WebAssembly), inherited from the original project and not tested in this fork

### What depends on the server

| Point | Dependency |
|---|---|
| Container sorting, Team Finder and other 15.40 adjustments | Changes to the [Canary fork](https://github.com/lucasgiovannibr/canary) |
| Store images | Address the server sends on login (`coinImagesURL` in `config.lua` of it) |
| Login panel, tips, account creation | A website that responds to addresses of `Services` in [init.lua](init.lua) |
| Friends list, invites and search from the Social window | Changes to the [Canary fork](https://github.com/lucasgiovannibr/canary); the original Canary does not implement |

## Quick start

1. Clone the repository:

   ```powershell
   git clone --branch client-main --origin online-source-code-backup-client https://github.com/Galog33/kinetix-otc.git
   ```

2. [Compile the client](#building). The repository does not include the executable.
3. Place the 15.40 assets in `data/things/1540/` and `data/sounds/1540/` (see [Assets](#assets)).
4. Point the client to your server in [init.lua](init.lua) (see [Configuration](#configuration)).
5. Execute the `otclient` in the folder containing the `init.lua`.

Changes only in Lua, OTUI, HTML, CSS or images **do not require recompiling**: restart the client or reload the module.

## Configuration

### Servers

`Servers_init`, in [init.lua](init.lua), lists the servers. The key is the host or the login URL:

```lua
Servers_init = {
    ["http://127.0.0.1:8000/api/login"] = {
        port = 7175,
        httpLogin = true,
        useAuthenticator = false
    }
}
```

- With **one** entry, the login screen hides host and port.
- There is no version field: a `protocol` placed here is ignored.
- A server already saved in user preferences has priority over the list.

The values coming from the repository point to a local development environment. Change them before distributing the client.

### Services

`Services`, in the same file, defines optional addresses:

| Key | Usage |
|---|---|
| `status` | Bottom panel data of the login screen |
| `hints` | Tips displayed on the login screen |
| `createAccount` | Start Your Journey and Create a new Character |
| `recoverAccount`, `manageAccount` | Password recovery and Manage Account |
| `getCoinsUrl` | Coins purchase page |
| `clientAssets` | Automatic assets download, disabled by default ([details](docs/client-assets-auto-install.md)) |
| `updater` | Automatic client update, disabled by default |

### Assets

Game assets are not versioned in this repository. They are located in `data/things/1540/` and `data/sounds/1540/`, copied manually or downloaded by the client when `clientAssets.enabled` is enabled.

### Other files

| File | Purpose |
|---|---|
| `data/setup.otml` | Game parameters (viewport, timings, fonts) |
| `config.ini` | Graphics atlas and fonts |
| `otclientrc.lua` | Custom code executed at the end of boot |
| `src/framework/config.h` | Build options (encryption, Discord RPC) |

## Building

Dependencies are managed by **vcpkg** in manifest mode ([vcpkg.json](vcpkg.json)). Define the `VCPKG_ROOT` variable and use the commit indicated in `builtin-baseline`.

### Windows (CMake)

Requirements: Windows 11, Visual Studio 2026 with C++, ATL, and the English language pack. In "Developer PowerShell":

```powershell
cmake --preset windows-release -DTOGGLE_BIN_FOLDER=ON -DOPTIONS_ENABLE_IPO=OFF
```

```powershell
cmake --build --preset windows-release
```

The executable is output to `build/windows-release/bin/`. Without `TOGGLE_BIN_FOLDER=ON`, it is written to the project root and replaces the existing `otclient.exe`.

The [tools/build_local.cmd](tools/build_local.cmd) script performs both steps. It uses the `VCPKG_ROOT` defined or the `vcpkg` folder in the root of the same disk; the Visual Studio path is fixed, adjust it for your machine.

Guides: [CMake](docs/building/windows-%28cmake%29.md) · [Visual Studio solution](docs/building/windows-%28visual-studio-solution%29.md) (`vc18/otclient.sln`)

### Other platforms

Inherited from the original project; this fork is developed and tested only on Windows.

| Target | Reference |
|---|---|
| Linux | `cmake --preset linux-release` · [Ubuntu](docs/building/ubuntu.md) · [Debian](docs/building/debian.md) · [WSL Ubuntu](docs/building/wsl-ubuntu.md) · [WSL Debian](docs/building/wsl-debian.md) |
| macOS | `cmake --preset macos-release` |
| Android | [android/BUILDING.md](android/BUILDING.md) |
| Browser | `Dockerfile.browser` and `Dockerfile.browser.sh` |
| Docker (Linux) | `docker build -t otclient .` |

To reuse the vcpkg cache between presets and worktrees, see the [shared build cache](docs/development/shared-build-cache.md).

## Tests and CI

### Offline Lua suites

Screens are tested without a server: the suite opens the client, simulates players and packets, checks the result, and saves screen captures. There is a folder per suite in `tests/lua/`.

```powershell
powershell -File tools\run_lua_tests.ps1 -Suite forge
```

Requires a `otclient.exe` compiled in the root. User configuration files are copied before and restored after.

### C++ tests

Use GoogleTest and cover map, OTML, text encoding, and interface styles:

```powershell
cmake --preset windows-tests
```

```powershell
cmake --build --preset windows-tests
```

```powershell
ctest --test-dir build/windows-tests --output-on-failure
```

### CI

The workflows of `.github/workflows/` come from the original project: compile for Windows, Linux, macOS, Android, Web, and Docker, check Lua file syntax, and run static analysis. Offline suites do not run on CI. The `pages.yml` workflow, from this fork, publishes the project website.

## Project structure

| Path | Content |
|---|---|
| `src/framework/` | Engine: window, graphics, UI, network, sound |
| `src/client/` | Tibia logic: map, creatures, items, protocol |
| `modules/` | Client modules in Lua, OTUI, and HTML |
| `mods/` | Extra modules (bot, profiles, buttons) |
| `data/` | Images, fonts, styles, languages, particles and assets |
| `data/styles/` | Design system: tokens and components `Tibia*` |
| `site/` | Project website (ready HTML pages) |
| `docs/` | Compilation and format guides from the original project |
| `tests/` | C++ tests and offline suites in `tests/lua/` |
| `tools/` | Local build, execution of suites and data generators |
| `android/`, `browser/` | Ports for Android and WebAssembly |
| `vc18/` | Visual Studio solution |
| `records/` | Session recordings `.cam` ([how to use](records/README.md)) |

The `mods/game_bot` allows automation in the client. If your server does not accept bots, remove it from `load-later` in `mods/client_mods/mods.otmod`.

## Contributing

- New code writes directly the behavior of 15.40, without `if getClientVersion()`.
- New `.cpp` file enters both `src/CMakeLists.txt` **and** `vc18/otclient.vcxproj`.
- New C++ to Lua binding is also declared in `meta.lua`.
- New `GameFeature` only for option that binds and unbinds, in `src/client/const.h` **and** in `modules/gamelib/const.lua`, with the same number.
- OpenGL calls only in the main thread (`g_mainDispatcher`).
- Changes in asset download follow the rules of [AGENTS.md](AGENTS.md).
- Style defined in `.editorconfig`.

General client issues, unrelated to changes in this fork: [original project issues](https://github.com/opentibiabr/otclient/issues).

## Credits and license

- [Lucas Giovanni](https://github.com/lucasgiovannibr): updates and maintenance of this fork
- [edubart/otclient](https://github.com/edubart/otclient): project that gave rise to the client
- [mehah/otclient](https://github.com/mehah/otclient) and [opentibiabr/otclient](https://github.com/opentibiabr/otclient): OTClient Redemption, base of this fork, with [its contributors](https://github.com/opentibiabr/otclient/graphs/contributors)
- Community in [OTClient Redemption Discord](https://discord.gg/tUjTBZzMCy)

Distributed under the [MIT license](LICENSE). Tibia is a trademark of CipSoft GmbH; this project is not affiliated with CipSoft.
