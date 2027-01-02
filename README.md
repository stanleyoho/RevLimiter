<h1 align="center">Revlimiter</h1>

<p align="center">Know when you're near the redline: Claude Code, Codex and Gemini (via Antigravity) usage limits in your macOS menu bar.</p>

<p align="center">English | <a href="README.zh-TW.md">繁體中文</a></p>

<p align="center">
  <a href="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml"><img src="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/stanleyoho/revlimiter/releases/latest"><img src="https://img.shields.io/github/v/release/stanleyoho/revlimiter" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-lightgrey" alt="macOS 14+">
</p>

<p align="center">
  <img src="docs/images/hero-en.png" width="880" alt="Revlimiter in the menu bar, as a floating pill and as a panel with Claude, Codex and Gemini limits (example data)">
</p>

[Website](https://revlimiter.jslab.studio/) · [Install](#install) · [First launch](#first-launch) · [Set up](#set-up) · [Privacy](#privacy--security) · [User guide](docs/user-guide.md) · [Changelog](CHANGELOG.md)

## Features

- See how much of each limit you have used and when it resets, from the menu bar or a floating pill you can drag anywhere.
- Works with Claude Code, Codex, Grok and Gemini through the Antigravity CLI. Gemini CLI is not supported.
- Get a notification when a limit crosses your warning or critical threshold.
- Optional **Insights** window with your usage history and habits. Off by default.
- Free and open source, with no server, account or telemetry.
- English and Traditional Chinese, Apple silicon and Intel, macOS 14 or later.

<p align="center">
  <img src="docs/images/insights-en.png" width="880" alt="Insights window with daily token usage and a 26-week activity calendar (example data)">
</p>

## Install

**Homebrew**

```sh
brew trust stanleyoho/tap
brew install --cask stanleyoho/tap/revlimiter
```

**DMG:** download it from the [latest release](https://github.com/stanleyoho/revlimiter/releases/latest) and drag Revlimiter to **Applications**.

## First launch

Revlimiter is **not notarized** by Apple, so macOS blocks the first launch. You only need to do this once.

**macOS 15 and later**

1. Open Revlimiter. When macOS warns you, click **Done** (or **Cancel**), not **Move to Trash**.
2. Open **System Settings → Privacy & Security**, scroll to **Security** and click **Open Anyway** next to Revlimiter. The button stays for about an hour after a blocked launch.
3. Confirm with your password or Touch ID, then click **Open**.

**macOS 14:** Control-click Revlimiter in Applications, choose **Open**, then click **Open** again.

**If neither works** (for example "Revlimiter is damaged and can't be opened"), run this in Terminal. It turns off a macOS safety check for this app, so only use it on a copy from this project's Releases page or Homebrew tap.

```sh
xattr -dr com.apple.quarantine /Applications/Revlimiter.app
```

Allow notifications when macOS asks if you want threshold alerts.

## Set up

Click Revlimiter in the menu bar, then the gear, to open Settings.

| Service | What to do |
|---------|------------|
| Claude Code | Needs a subscription. Turn on **Show Claude usage** in Settings, then use Claude Code once. |
| Codex | Sign in to Codex CLI with your ChatGPT account. |
| Grok | Install the official Grok CLI and run `grok login`. Hidden until installed. |
| Gemini | Install the [Antigravity CLI](https://antigravity.google/) (`brew install --cask antigravity-cli`, 1.5.22 or later), then run `agy` to sign in. |

Codex, Grok and Gemini refresh within about five minutes. See the [user guide](docs/user-guide.md) for the menu bar, Settings and Insights.

### Claude Code

**Show Claude usage** adds Revlimiter to the status line in `~/.claude/settings.json`. Your current status line keeps working. Turn the switch off to restore it.

**Still missing?** Check your subscription and trust the project folder. Then check for `disableAllHooks`, a project-specific `statusLine` or a custom `CLAUDE_CONFIG_DIR`. Numbers only refresh while you use Claude Code. [How it works and manual cleanup](docs/user-guide.md#claude-code)

## Privacy & security

- **Codex:** reads your sign-in from `~/.codex/auth.json` and sends it only to `chatgpt.com` to get your usage.
- **Claude Code:** reads local files. It never reads your Claude login token or contacts Anthropic directly.
- **Gemini:** runs the official `agy` command, which connects to Google itself. Revlimiter does not read its sign-in files.
- **Grok:** runs the official Grok CLI, which connects to xAI itself. Revlimiter does not read its sign-in files.
- **Updates:** checks `api.github.com` once a day. You can turn this off in Settings.
- **Insights:** reads local agent logs only after you turn it on. Nothing is uploaded or written to disk.

See the [full list of files and hosts](docs/user-guide.md#data-and-network). To report a security issue, see [SECURITY.md](SECURITY.md).

## Update & uninstall

If you turned on **Show Claude usage**, turn it off before uninstalling. Otherwise its entry stays in `~/.claude/settings.json`.

| | Homebrew | DMG |
|---|---|---|
| Update | `brew upgrade --cask revlimiter` | Quit Revlimiter and replace the app with the new version |
| Uninstall | `brew uninstall --cask revlimiter` | Quit Revlimiter and delete the app |
| Uninstall with data | `brew uninstall --zap --cask revlimiter` | Follow the [user guide](docs/user-guide.md#remove-all-data-dmg) |

## Help

- **A service shows no data:** sign in again following the [setup steps](#set-up) and wait five minutes. For Claude Code, see [Still missing?](#claude-code)
- **Report a problem:** in Settings, click **Report a problem…**. You can review and edit the report before it becomes a public issue.
- **Change the language:** see the [user guide](docs/user-guide.md#language).

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) to build and test. Never paste tokens, `auth.json` or request headers into an issue.

## Not affiliated

Revlimiter is an independent project. It is not affiliated with, endorsed by, or sponsored by Anthropic, OpenAI, Google, or xAI. Claude, Claude Code, ChatGPT, Codex, Gemini, Grok and Antigravity are trademarks of their respective owners; their names and logos are used only to identify the services Revlimiter reads.

## License

[MIT](LICENSE)
