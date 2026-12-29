# Revlimiter user guide

English | [繁體中文](user-guide.zh-TW.md)

Details that go beyond the [README](../README.md). To install and set up Revlimiter, start there.

[Menu bar and pill](#menu-bar-and-pill) · [Settings](#settings) · [Insights](#insights) · [Codex and Gemini](#codex-and-gemini) · [Claude Code](#claude-code) · [Data and network](#data-and-network) · [Language](#language) · [Verify a download](#verify-a-download) · [Remove all data](#remove-all-data-dmg)

## Menu bar and pill

Revlimiter has no Dock icon. It lives in two places:

- **Menu bar item.** Shows a coloured dot per provider, followed by that provider's highest 5-hour and highest weekly percentages (for example `6/45`); a provider with only one of the two shows just that one. The numbers are tinted when they cross your warning or critical threshold. Click it to open the detail panel with each limit and its reset time.
- **Floating pill.** A small bar with each provider's icon and its highest usage. Drag it to move it; click it to open or close the panel. You can turn it off in Settings.

## Settings

In the panel, the gear opens **Settings**:

- Warning and critical thresholds (notifications fire when a limit crosses them).
- **Turn on Insights:** the switch for the Insights window (off by default).
- Launch at login.
- Show or hide the floating pill, and reset its position to the top right.
- **Menu bar:** Turn off **Show menu bar icon** to hide the icon and click the floating pill to open the panel. If you hide the pill too, the icon returns automatically. **Show usage in menu bar**, plus one switch per service. A service you turn off is also hidden from the floating pill; its panel card and notifications stay. While the menu bar icon is shown, it displays the RL icon if usage is off or every service is off.

## Insights

The panel's chart button opens **Insights**, a separate window with a switcher for Claude Code, Codex and Gemini (Antigravity) and four tabs: **Usage**, **Calendar**, **Insights** and **Fun stats**. It is off until you press **Enable** in the window or turn on **Turn on Insights** in Settings. Insights scans all logs the first time you open it. Each time you reopen it and every 5 minutes while it stays open, it rereads only new or changed files. Quitting the app or turning off Insights clears the cache. Gemini only records when and where you used it, so token and tool numbers show "Not provided". Turning the switch off in Settings returns the window to the opt-in screen.

## Codex and Gemini

- **Codex:** if the sign-in has expired, Revlimiter falls back to the last numbers in the Codex session logs (`~/.codex/sessions/`). It shows “Not set up on this Mac” when setup is missing.
- **Gemini:** Revlimiter runs `agy usage --json` every five minutes. The Antigravity app can stay closed. You can also install the CLI with `curl -fsSL https://antigravity.google/cli/install.sh | bash`. The Gemini card tells you when to install, sign in to or update agy.

## Claude Code

In Settings, turn on **Show Claude usage**, then use Claude Code once. Revlimiter checks local samples every 30 seconds. Only Claude Code activity refreshes the numbers. The status line does not supply a Fable weekly limit or plan name.

**Plan badge.** With valid usage, Revlimiter runs the local Claude CLI (`claude auth status --json`) and uses only login status and subscription type. The badge shows the current CLI account’s plan. Historical samples have no account identity and may include other accounts. If signed out, the CLI is unavailable, fails or times out, or the plan is unrecognized, usage stays visible without a badge.

**Percentages.** For each period, Revlimiter uses the highest percentage among samples taken within 30 minutes of the latest sample. A mid-period reduction can take about 30 minutes of continued sampling to appear.

**Still missing?** Check your subscription and trust the project folder. Check for `disableAllHooks`, a project-specific `statusLine` or a custom `CLAUDE_CONFIG_DIR`. Automatic setup uses the default user configuration.

**Files.** Revlimiter reads and edits `~/.claude/settings.json`, backs it up to `settings.json.before-revlimiter` (with a timestamp on collision), saves restore data in `revlimiter-restore.json` and installs `revlimiter-statusline.sh` alongside it. The script checks the transcript modification time and forwards stdin to your original command. It stores the format version, sample time and `rate_limits` under `~/Library/Application Support/Revlimiter/claude-usage/` using the session ID as the filename. Revlimiter reads those files and refreshes `active`. Claude usage collection reads no login token and makes no direct request to Anthropic.

**Manual cleanup.** Turn the switch off before uninstalling. For manual cleanup, compare the backup with current settings and restore just the original `statusLine` (remove it if previously absent). Check that no command references the script, then delete the script, restore file and usage directory. Delete backups once you no longer need them. Without a fresh marker the script stops saving samples after 24 hours.

## Data and network

**Network.** Revlimiter contacts these hosts directly:

- `chatgpt.com` (`/backend-api/wham/usage`) for Codex usage.
- `api.github.com` (`/repos/stanleyoho/revlimiter/releases/latest`) once a day for update checks. You can turn this off in Settings.

**What it reads:**

- Only when you click **Report a problem…**: Revlimiter crash reports in `~/Library/Logs/DiagnosticReports/`.
- `~/.codex/auth.json`.
- `~/.codex/sessions/` logs (fallback only).
- Only with **Show Claude usage** enabled: `~/.claude/settings.json` and `~/Library/Application Support/Revlimiter/claude-usage/`. For valid samples, Revlimiter reads login status and subscription type from the local Claude CLI’s JSON output. The status line script checks the transcript modification time without reading the contents.
- Only when Insights is turned on: `~/.claude/projects/` (Claude Code session logs), `~/.codex/sessions/` (Codex session logs) and `~/.gemini/antigravity-cli/` (Antigravity history). From these it reads only timestamps, token counts, model names, tool names and results, project folders, app versions and compaction markers. Conversation text is never kept or logged. Everything is computed on this Mac, held in memory and never uploaded or written to disk.
- Gemini usage comes from the official `agy` command’s standard output. Revlimiter does not read its sign-in files.

**What it writes:**

- Only with **Show Claude usage** enabled: `~/.claude/settings.json`, `~/.claude/settings.json.before-revlimiter*`, `~/.claude/revlimiter-restore.json`, `~/.claude/revlimiter-statusline.sh` and `~/Library/Application Support/Revlimiter/claude-usage/`.
- `~/Library/Application Support/Revlimiter/snapshots.json`: usage numbers, labels, reset times and timestamps.
- Its own UserDefaults: thresholds, pill position, menu bar visibility, alert state and update check state (`claudeUsageEnabled`, `checkForUpdates`, `updateLastCheck`, `updateLatestVersion`, `updateLatestURL`, `updateDismissedVersion`, `updateNotifiedVersion`).

The official `agy` CLI connects to Google and writes its own files under `~/.gemini`. The official Grok CLI connects to xAI and writes files, including logs, under `~/.grok`. Its usage query is undocumented and may break with CLI updates.

It also posts local notifications.

Tokens are never logged, stored or sent anywhere except the provider's own endpoint.

It does not request Accessibility, Screen Recording or Full Disk Access.

## Language

Revlimiter uses whichever of English or Traditional Chinese comes first in your macOS preferred languages (zh-Hant, zh-TW and zh-HK count as Traditional Chinese), and English if neither is listed. To change only Revlimiter, open **System Settings → General → Language & Region → Applications**, add Revlimiter, pick a language, then relaunch it. After you switch language, labels from the last saved data may stay in the old language until the next refresh.

## Verify a download

Put the `.sha256` file from the same release next to the dmg and run this, replacing `1.2.0` with your version:

```sh
cd ~/Downloads
shasum -a 256 -c Revlimiter-1.2.0.dmg.sha256
```

It prints `Revlimiter-1.2.0.dmg: OK` when the file is intact. Releases tagged `-rc` are test builds. Use the latest release instead.

## Remove all data (DMG)

If you turned on **Show Claude usage**, turn it off in Settings first. Then quit Revlimiter, delete it from Applications and run:

```sh
rm -rf ~/Library/Application\ Support/Revlimiter
defaults delete io.github.stanleyoho.revlimiter
```
