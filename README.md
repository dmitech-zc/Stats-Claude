<a id="readme-top"></a>

<!-- PROJECT SHIELDS -->
<div align="center">

[![Release][release-shield]][release-url]
[![Platform][platform-shield]][platform-url]
[![Swift][swift-shield]][swift-url]
[![License: MIT][license-shield]][license-url]
[![Stars][stars-shield]][stars-url]
[![Issues][issues-shield]][issues-url]

</div>

<!-- PROJECT LOGO -->
<br />
<div align="center">
  <a href="https://github.com/dmitech-zc/Stats-Claude">
    <img src="docs/images/logo.png" alt="Stats Claude logo" width="120" height="120">
  </a>

  <h1 align="center">Stats Claude</h1>

  <p align="center">
    Your Claude plan limits, always one glance away in the macOS menu bar.
    <br />
    5-hour &amp; weekly limits · pace forecast · usage history · local token &amp; cost stats
    <br />
    <br />
    <a href="https://github.com/dmitech-zc/Stats-Claude/releases/latest"><strong>Download »</strong></a>
    ·
    <a href="#installation">Install</a>
    ·
    <a href="https://github.com/dmitech-zc/Stats-Claude/issues/new?labels=bug">Report Bug</a>
    ·
    <a href="https://github.com/dmitech-zc/Stats-Claude/issues/new?labels=enhancement">Request Feature</a>
  </p>

  <img src="docs/images/menubar-text.png" alt="Menu bar: 5h 42% · 7d 63%" width="420">
  <br />
  <img src="docs/images/menubar-rings.png" alt="Menu bar, rings style with countdown" width="420">
</div>

<!-- TABLE OF CONTENTS -->
<details>
  <summary>Table of Contents</summary>
  <ol>
    <li>
      <a href="#about-the-project">About The Project</a>
      <ul>
        <li><a href="#features">Features</a></li>
        <li><a href="#screenshots">Screenshots</a></li>
        <li><a href="#built-with">Built With</a></li>
      </ul>
    </li>
    <li>
      <a href="#getting-started">Getting Started</a>
      <ul>
        <li><a href="#prerequisites">Prerequisites</a></li>
        <li><a href="#installation">Installation</a></li>
      </ul>
    </li>
    <li><a href="#usage">Usage</a></li>
    <li><a href="#how-it-works">How It Works</a></li>
    <li><a href="#privacy">Privacy</a></li>
    <li><a href="#roadmap">Roadmap</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>

<!-- ABOUT THE PROJECT -->
## About The Project

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/limits-dark.png">
    <img src="docs/images/limits-light.png" alt="Limits tab" width="420">
  </picture>
</div>

If you live in Claude Code, you know the feeling: you're deep in a task and suddenly hit the 5-hour or weekly limit.
**Stats Claude** (the app is called *Claude Usage Bar*) puts the same numbers you see in `/usage` right into the macOS menu bar,
tells you whether your current pace will last until the reset, and warns you before you run out.

It is a tiny native app — Swift, SwiftUI and AppKit, no Electron, no background services, no accounts.

### Features

- 📊 **Menu bar at a glance** — percentages or two progress rings, colored green → orange → red, optional countdown to the 5-hour reset.
- 🔮 **Pace forecast** — compares your usage with an even pace and predicts when the limit runs out ("at this pace it lasts until reset").
- 🧩 **Every limit** — 5-hour window, weekly limit, per-model weekly limits, plus a weekly breakdown by source (Claude Code / Chats / Cowork).
- 📈 **History** — chart of the 5-hour and weekly limits over 24 hours or 7 days, stored locally.
- 🪙 **Token & cost stats** — reads local Claude Code logs and shows tokens by model and project for today / 7 / 30 days, with an estimated cost at API list prices.
- 🔔 **Notifications** — at configurable thresholds (80% / 95% by default) and when a limit resets.
- ⚡ **Adaptive polling** — every 2 min above 80%, 5 min above 50%, otherwise 10 min; backs off on HTTP 429.
- ⌨️ **Global hotkey ⌥⌘U**, launch at login, one-click `claude auth login` if the CLI is signed out.
- 🌍 **English & Russian UI** — follows the system language, switchable in Settings.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

### Screenshots

<table>
  <tr>
    <td align="center"><b>History</b></td>
    <td align="center"><b>Tokens</b></td>
    <td align="center"><b>Settings</b></td>
  </tr>
  <tr>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/history-dark.png">
        <img src="docs/images/history-light.png" alt="History tab" width="280">
      </picture>
    </td>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/tokens-dark.png">
        <img src="docs/images/tokens-light.png" alt="Tokens tab" width="280">
      </picture>
    </td>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
        <img src="docs/images/settings-light.png" alt="Settings tab" width="280">
      </picture>
    </td>
  </tr>
</table>

<sub>Screenshots use demo data.</sub>

### Built With

[![Swift][swift-badge]][swift-url]
[![SwiftUI][swiftui-badge]][swiftui-url]
[![Swift Charts][charts-badge]][charts-url]
[![AppKit][appkit-badge]][appkit-url]

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- GETTING STARTED -->
## Getting Started

### Prerequisites

- macOS 13 Ventura or later (Apple Silicon or Intel)
- [Claude Code](https://docs.claude.com/en/docs/claude-code) installed and signed in with a Claude subscription
  ```sh
  claude auth login
  ```

### Installation

#### Download (recommended)

1. Download **`ClaudeUsageBar-<version>.zip`** from the [latest release](https://github.com/dmitech-zc/Stats-Claude/releases/latest) and unzip it.
2. Move **Claude Usage Bar.app** to `~/Applications` or `/Applications`.
3. Open it. The first time, right-click the app → **Open** (see the note below).
4. Look for the gauge icon in the menu bar. Optionally enable **Settings → Launch at login**.

> [!NOTE]
> The app is ad-hoc signed and not notarized, so Gatekeeper warns on first launch. Right-click the app → **Open** once. If macOS still blocks it, run:
> ```sh
> xattr -dr com.apple.quarantine "/Applications/Claude Usage Bar.app"
> ```

#### Build from source

Building requires the Xcode **Command Line Tools** (full Xcode is not required): `xcode-select --install`.

1. Clone the repo
   ```sh
   git clone https://github.com/dmitech-zc/Stats-Claude.git
   cd Stats-Claude
   ```
2. Build, install to `~/Applications` and launch
   ```sh
   ./build.sh install
   ```

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- USAGE -->
## Usage

| Action | How |
|---|---|
| Open the panel | Click the menu bar item or press **⌥⌘U** |
| Refresh now | **⌘R** in the panel |
| Switch menu bar style | Settings → Style: *Percent* / *Rings* |
| Show only one limit | Settings → Show: *5h + week* / *5h* / *Week* |
| Countdown to the 5h reset | Settings → *Time until 5h reset* |
| Notification thresholds | Settings → Notifications |
| Language | Settings → Language: *System* / *English* / *Русский* |
| Quit | **⌘Q** in the panel |

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- HOW IT WORKS -->
## How It Works

```mermaid
flowchart LR
    K[(macOS Keychain<br/>Claude Code-credentials)] -->|OAuth token| A[Stats Claude]
    A -->|GET /api/oauth/usage| API[api.anthropic.com]
    A -->|refresh when expired| T[platform.claude.com<br/>/v1/oauth/token]
    L[(~/.claude/projects/**/*.jsonl)] -->|token counts| A
    A --> M[Menu bar + panel]
```

- **Limits** come from the same endpoint Claude Code uses for `/usage`. The token is read from the Keychain item that Claude Code creates, via `/usr/bin/security`.
- **Token refresh** mirrors the CLI: when the access token expires, it is refreshed and written back to the Keychain, keeping all other fields. Payloads are written through argv (`security -i` silently truncates lines around 4 KB) and verified by reading back.
- **Pace** uses recent samples (last 45 min for the 5-hour window, 12 h for the week), falling back to the average since the window started.
- **Token stats** are parsed incrementally from Claude Code logs (only new bytes are read after the first scan). Costs use API list prices with 1.25× / 2× cache-write and per-model cache-read rates — see `Pricing` in [`LocalStats.swift`](Sources/ClaudeUsageBar/LocalStats.swift).
- **App icon** is drawn in code by [`Tools/make-icon.swift`](Tools/make-icon.swift).

<details>
  <summary>Project layout</summary>

| File | Purpose |
|---|---|
| `main.swift`, `AppDelegate.swift` | NSStatusItem + popover, menu bar rendering, hotkey |
| `UsageStore.swift` | state, adaptive polling, 429 backoff, login check |
| `UsageService.swift` | usage API request and parsing |
| `Credentials.swift` | Keychain access and token refresh |
| `History.swift` | sample history and pace forecast |
| `Notifier.swift` | notifications, formatting helpers |
| `LocalStats.swift` | log scanner, aggregation, pricing |
| `HotKey.swift` | Carbon global hotkey |
| `Settings.swift`, `L10n.swift` | preferences, EN/RU strings |
| `PanelView.swift` | SwiftUI panel: Limits / History / Tokens / Settings |

</details>

> [!WARNING]
> The usage endpoint is undocumented and may change. Unknown limits are still displayed, and errors show up as ⚠︎ in the menu bar.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- PRIVACY -->
## Privacy

- No telemetry, no third-party servers. The app talks only to `api.anthropic.com` and `platform.claude.com`.
- Your token never leaves the Keychain except in requests to those endpoints.
- History is stored in `~/Library/Application Support/ClaudeUsageBar/history.json`; log stats are computed in memory.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- ROADMAP -->
## Roadmap

- [x] 5-hour and weekly limits in the menu bar
- [x] Pace forecast and notifications
- [x] Usage history chart
- [x] Local token and cost statistics
- [x] English and Russian UI
- [x] Prebuilt universal release (Apple Silicon + Intel)
- [ ] Notarized DMG
- [ ] Desktop widget (WidgetKit)
- [ ] Configurable hotkey
- [ ] More languages

See the [open issues](https://github.com/dmitech-zc/Stats-Claude/issues) for proposed features and known issues.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- CONTRIBUTING -->
## Contributing

Contributions are welcome! If you have an idea, open an issue with the `enhancement` label, or:

1. Fork the project
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a pull request

UI strings are written inline as `tr("English", "Русский")` — adding a language means extending [`L10n.swift`](Sources/ClaudeUsageBar/L10n.swift).

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- LICENSE -->
## License

Distributed under the MIT License. See [`LICENSE`](LICENSE) for more information.

Stats Claude is an independent project and is not affiliated with or endorsed by Anthropic. "Claude" is a trademark of Anthropic.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- ACKNOWLEDGMENTS -->
## Acknowledgments

- [Best-README-Template](https://github.com/othneildrew/Best-README-Template)
- [Shields.io](https://shields.io)
- [SF Symbols](https://developer.apple.com/sf-symbols/)

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- MARKDOWN LINKS & IMAGES -->
[release-shield]: https://img.shields.io/github/v/release/dmitech-zc/Stats-Claude?style=for-the-badge
[release-url]: https://github.com/dmitech-zc/Stats-Claude/releases/latest
[platform-shield]: https://img.shields.io/badge/macOS-13%2B-000000?style=for-the-badge&logo=apple&logoColor=white
[platform-url]: https://www.apple.com/macos/
[swift-shield]: https://img.shields.io/badge/Swift-6-F05138?style=for-the-badge&logo=swift&logoColor=white
[license-shield]: https://img.shields.io/github/license/dmitech-zc/Stats-Claude?style=for-the-badge
[license-url]: https://github.com/dmitech-zc/Stats-Claude/blob/main/LICENSE
[stars-shield]: https://img.shields.io/github/stars/dmitech-zc/Stats-Claude?style=for-the-badge
[stars-url]: https://github.com/dmitech-zc/Stats-Claude/stargazers
[issues-shield]: https://img.shields.io/github/issues/dmitech-zc/Stats-Claude?style=for-the-badge
[issues-url]: https://github.com/dmitech-zc/Stats-Claude/issues
[swift-badge]: https://img.shields.io/badge/Swift-F05138?style=for-the-badge&logo=swift&logoColor=white
[swift-url]: https://www.swift.org
[swiftui-badge]: https://img.shields.io/badge/SwiftUI-0D96F6?style=for-the-badge&logo=swift&logoColor=white
[swiftui-url]: https://developer.apple.com/xcode/swiftui/
[charts-badge]: https://img.shields.io/badge/Swift%20Charts-8B5CF6?style=for-the-badge&logo=apple&logoColor=white
[charts-url]: https://developer.apple.com/documentation/charts
[appkit-badge]: https://img.shields.io/badge/AppKit-1F2937?style=for-the-badge&logo=apple&logoColor=white
[appkit-url]: https://developer.apple.com/documentation/appkit
