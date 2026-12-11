```
   _  __    _     ____      ____  ____    _    ____ _____      ____ _      _____    _    _   _ _____ ____
  |  \/  |  / \   / ___|    / ___||  _ \  / \  / ___| ____|    /____| |    |____|   / \  | \ | | ____|  _ \
  | |\/| | / _ \ | |       \___ \| |_) |/ _ \| |    |  _|     | |   | |    |  _|   / _ \ |  \| |  _| | |_) |
  | |  | |/ ___ \| |___     ___) |  __// ___ \ |___ | |___    | |___| |___ | |___ / ___ \| |\  | |___|  _ <
  |_|  |_/_/   \_\_____|   |____/|_|  /_/   \_\____||_____|    \____|_____|_____/_/   \_\_| \_|_____|_| \_\

```

A small, interactive shell script to safely reclaim disk space on macOS by cleaning caches and other unnecessary developer artifacts.

This tool is intended for developers who see large, unexplained "System Data" or otherwise need a reliable way to remove developer-related disk bloat.

---

## Overview

`mac-space-cleaner` helps you safely analyze and remove files that commonly consume space on developer machines, including caches and build artifacts. The script is interactive, shows size estimates before deleting, and supports a dry-run mode so you can preview changes.

Key capabilities:

- `--dry-run` simulation mode (no files are removed)
- Auto-detects reinstallable project bloat in common workspace roots such as `~/projects`, `~/dev`, `~/workspace`, and `~/Documents`
- Targets high-yield cleanup areas like `mediaanalysisd`, `node_modules`, `ios/Pods`, Android build folders, emulators, and SDK system images
- Offers optional cleanup for heavy local tool state such as Codex sessions and VS Code `workspaceStorage`
- Final report showing reclaimed space and optional reboot prompt

---

## Requirements

- macOS (Intel or Apple Silicon)
- Bash (sh-compatible shell)
- Administrator privileges only if an optional reboot is performed

---

## Installation

Clone the repository and make the script executable:

```bash
git clone https://github.com/MatheusWAlvarenga/mac-space-cleaner.git
cd mac-space-cleaner
chmod +x mac-space-cleaner.sh
```

---

## Usage

Run the script (recommended to try `--dry-run` first):

```bash
./mac-space-cleaner.sh --dry-run
```

To perform the actual cleanup, run without `--dry-run`:

```bash
./mac-space-cleaner.sh
```

The script will present an interactive menu and show estimated sizes before any deletion.

Common high-yield areas now covered by the script include:

- macOS media analysis cache in `~/Library/Containers/com.apple.mediaanalysisd`
- Reinstallable project dependencies such as `node_modules` and `ios/Pods`
- Android native build output such as `android/app/build`, `android/app/.cxx`, and `android/.gradle`
- Android emulators in `~/.android/avd` and SDK system images in `~/Library/Android/sdk/system-images`
- Optional local tool state like `~/.codex/sessions` and VS Code `workspaceStorage`

---

## Screenshots

<img width="711" height="152" alt="Screenshot 2025-12-26 at 18 28 50" src="https://github.com/user-attachments/assets/b1caad80-cea3-4002-a9ff-83df6ae35e32" />

<img width="711" height="317" alt="Screenshot 2025-12-26 at 18 29 12" src="https://github.com/user-attachments/assets/8813d8f5-a8e6-4f66-8ebe-87f5ac7f146d" />

- Cleanup mode selection
- Estimated disk space before deletion
- Interactive confirmations
- Final cleanup report
- Deep mode now includes project artifact discovery and `mediaanalysisd`
- Aggressive mode adds Android emulator/system image cleanup plus optional Codex and VS Code state cleanup

---

## Safety Notes

This script permanently deletes files. Please:

- Read each confirmation prompt carefully.
- Always run with `--dry-run` first to verify what will be removed.
- Avoid running the script as the `root` user.

The author is not responsible for data loss. Use at your own risk.

---

## Contributing

Contributions are welcome. Ways to help:

- Open issues for bugs or feature requests
- Submit pull requests with improvements
- Suggest additional cache locations or refinements to estimation logic

Please follow standard GitHub contribution workflows and include documentation for changes.

---

## Roadmap

- Add a whitelist to exclude specific folders
- Export a cleanup report to a file
- Add scheduled execution / cron support
- Provide a `zsh` plugin or Homebrew formula

---

## License

This project is released under the MIT License. You can find the full license text in the [**LICENSE**](https://matheuswalvarenga.github.io/mac-space-cleaner) file.

Short summary:

- **Permissions:** commercial use, modification, distribution, private use.
- **Conditions:** include the copyright and license notice in all copies.
- **Limitations:** no warranty, authors not liable for damages.

If you'd like a different license (GPL, Apache 2.0, etc.), open an issue or submit a PR.
