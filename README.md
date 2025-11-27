# FluidVoice Monitor

A monitoring tool for [FluidVoice](https://fluidvoice.app) that automatically detects audio input failures and resets the audio device.

## Problem

FluidVoice occasionally loses audio input without warning - the app window appears but no audio is captured, resulting in empty transcriptions. This happens silently with no error in the UI.

## Solution

This monitor watches FluidVoice's log file and:
1. Detects failures (empty transcriptions, zero samples)
2. Automatically resets the audio input device
3. Notifies you when a reset occurs
4. Logs failures for analysis

## Installation

### Prerequisites

```bash
brew install terminal-notifier switchaudio-osx
```

### Setup

```bash
# Clone or copy to your projects folder
cd ~/Projects/fluidVoice-monitor

# Make executable
chmod +x fluid-monitor.sh

# Add alias to ~/.zshrc
echo 'alias fluid="~/Projects/fluidVoice-monitor/fluid-monitor.sh"' >> ~/.zshrc
source ~/.zshrc

# Install LaunchAgent (auto-start on login)
ln -sf ~/Projects/fluidVoice-monitor/com.bzl.fluid-monitor.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.bzl.fluid-monitor.plist
```

## Usage

```bash
fluid status          # Check monitor status and audio device
fluid stats           # Show transcription statistics (today/week/month/all time)
fluid reset "reason"  # Manual reset with logged reason
fluid help            # Show all commands
```

## How It Works

The monitor tails `/Users/bzl/Library/Logs/Fluid/fluid.log` and watches for:

- **Empty transcriptions** with confidence 0.1 (audio captured but silent)
- **Zero samples** (no audio data received at all)

After 2 consecutive failures, it:
1. Shows a macOS notification
2. Toggles the audio input device (switches away and back)
3. Logs the incident for later analysis

## Files

| File | Description |
|------|-------------|
| `fluid-monitor.sh` | Main script |
| `com.bzl.fluid-monitor.plist` | LaunchAgent for auto-start |
| `failures.log` | Log of detected failures (gitignored) |
| `daily_stats.csv` | Daily transcription stats (gitignored) |

## Logs

```bash
# Monitor output
tail -f ~/Library/Logs/fluid-monitor.log

# Failure analysis
cat ~/Projects/fluidVoice-monitor/failures.log
```

## Uninstall

```bash
launchctl unload ~/Library/LaunchAgents/com.bzl.fluid-monitor.plist
rm ~/Library/LaunchAgents/com.bzl.fluid-monitor.plist
```

## License

MIT
