# Changelog

All notable changes to this project will be documented in this file.

## [1.0.0] - 2025-11-27

### Added
- Initial release
- Auto-detection of FluidVoice audio input failures
  - Empty transcriptions (confidence 0.1)
  - Zero audio samples
- Automatic audio device reset via SwitchAudioSource
- macOS notifications using terminal-notifier with FluidVoice icon
- LaunchAgent for auto-start on login
- Failure logging with context for analysis
- Manual reset command with reason tracking
- Transcription statistics (today/week/month/all time)
- Daily stats tracking via CSV

### Commands
- `fluid status` - Check monitor and audio device status
- `fluid stats` - Show transcription statistics
- `fluid reset [reason]` - Manual reset with logging
- `fluid help` - Show available commands
