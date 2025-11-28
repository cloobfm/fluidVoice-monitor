#!/bin/bash
# Fluid Audio Monitor - detects audio input failures and auto-resets
#
# Usage:
#   fluid-monitor.sh          Run the monitor (normal mode)
#   fluid-monitor.sh reset    Manual reset (logs as override)
#   fluid-monitor.sh status   Show current status

LOG="/Users/bzl/Library/Logs/Fluid/fluid.log"
FAILURE_LOG="/Users/bzl/Projects/fluidVoice-monitor/failures.log"
STATS_FILE="/Users/bzl/Projects/fluidVoice-monitor/daily_stats.csv"
FAIL_THRESHOLD=2  # consecutive failures before reset

# Initialize stats file if needed
init_stats_file() {
  if [ ! -f "$STATS_FILE" ]; then
    echo "date,words,transcriptions" > "$STATS_FILE"
  fi
}

# Save today's stats (called periodically)
save_daily_stats() {
  init_stats_file
  local today=$(date '+%Y-%m-%d')
  local today_transcriptions=$(grep "Transcription completed:" "$LOG" 2>/dev/null | grep -v "confidence: 0.1)" | sed "s/.*completed: '\(.*\)' (confidence.*/\1/")
  local words=$(echo "$today_transcriptions" | tr ' ' '\n' | grep -c . 2>/dev/null || echo 0)
  local count=$(echo "$today_transcriptions" | grep -c . 2>/dev/null || echo 0)

  # Remove existing entry for today and add updated one
  grep -v "^$today," "$STATS_FILE" > "$STATS_FILE.tmp" 2>/dev/null || echo "date,words,transcriptions" > "$STATS_FILE.tmp"
  mv "$STATS_FILE.tmp" "$STATS_FILE"
  echo "$today,$words,$count" >> "$STATS_FILE"
}

fail_count=0
last_reset=0

notify() {
  terminal-notifier -title "Fluid Monitor" -message "$1" -sound default -sender "com.FluidApp.app"
}

# Manual reset with logging
manual_reset() {
  local reason="${1:-no reason provided}"

  echo "Manual FluidVoice audio reset"
  echo "=============================="

  # Log the manual override with full context
  {
    echo "########################################"
    echo "MANUAL OVERRIDE: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Reason: $reason"
    echo "Audio device: $(SwitchAudioSource -t input -c 2>/dev/null || echo 'unknown')"
    echo "----------------------------------------"
    echo "Context (last 20 lines from Fluid log):"
    tail -20 "$LOG" | sed 's/^/  /'
    echo "########################################"
    echo ""
  } >> "$FAILURE_LOG"

  echo "Logged to: $FAILURE_LOG"

  # Perform the reset
  current=$(SwitchAudioSource -t input -c)
  other=$(SwitchAudioSource -t input -a | grep -v "$current" | head -1)

  echo "Toggling: $current -> $other -> $current"
  SwitchAudioSource -t input -s "$other" 2>/dev/null
  sleep 0.5
  SwitchAudioSource -t input -s "$current" 2>/dev/null

  notify "Manual reset complete"
  echo "Done!"
  exit 0
}

# Show status
show_status() {
  echo "Fluid Monitor Status"
  echo "===================="
  echo "Audio device: $(SwitchAudioSource -t input -c 2>/dev/null || echo 'unknown')"
  echo "FluidVoice running: $(pgrep -x FluidVoice >/dev/null && echo 'yes' || echo 'no')"
  echo "Monitor running: $(launchctl list | grep -q fluid-monitor && echo 'yes' || echo 'no')"
  echo ""
  echo "Recent failures:"
  tail -20 "$FAILURE_LOG" 2>/dev/null || echo "  (none)"
  exit 0
}

# Show transcription stats
show_stats() {
  local days="${1:-7}"

  echo "FluidVoice Transcription Stats"
  echo "=============================="
  echo ""

  # Get log files (current + rotated)
  local logfiles="$LOG"

  # Today's stats
  local today=$(date '+%Y-%m-%d')
  local today_short=$(date '+%m-%d')

  echo "Daily breakdown (last $days days):"
  echo ""

  # Process each day
  for i in $(seq 0 $((days-1))); do
    local day=$(date -v-${i}d '+%Y-%m-%d')
    local day_short=$(date -v-${i}d '+%m-%d %a')

    # Extract transcriptions for this day (skip empty ones with confidence 0.1)
    local day_data=$(grep "^\[" "$LOG" 2>/dev/null | grep "$day\|$(date -v-${i}d '+%H:%M')" | grep "Transcription completed:" | grep -v "confidence: 0.1)" | sed "s/.*completed: '\(.*\)' (confidence.*/\1/")

    # For today, match by checking recent timestamps
    if [ $i -eq 0 ]; then
      day_data=$(grep "Transcription completed:" "$LOG" 2>/dev/null | grep -v "confidence: 0.1)" | tail -1000 | sed "s/.*completed: '\(.*\)' (confidence.*/\1/")
      # This is a simplification - ideally we'd parse dates properly
    fi

    local transcriptions=$(echo "$day_data" | grep -c . 2>/dev/null || echo "0")
    local words=$(echo "$day_data" | tr ' ' '\n' | grep -c . 2>/dev/null || echo "0")
    transcriptions=$(echo "$transcriptions" | tr -d '\n' | head -c 10)
    words=$(echo "$words" | tr -d '\n' | head -c 10)

    if [ "${transcriptions:-0}" -gt 0 ] 2>/dev/null; then
      printf "  %s: %4d words (%d transcriptions)\n" "$day_short" "$words" "$transcriptions"
    fi
  done

  echo ""
  echo "--- Today's Summary ---"

  # More accurate today calculation
  local today_transcriptions=$(grep "Transcription completed:" "$LOG" 2>/dev/null | grep -v "confidence: 0.1)" | sed "s/.*completed: '\(.*\)' (confidence.*/\1/")
  local total_words=$(echo "$today_transcriptions" | tr ' ' '\n' | grep -c . 2>/dev/null || echo 0)
  local total_count=$(echo "$today_transcriptions" | grep -c . 2>/dev/null || echo 0)
  local avg_confidence=$(grep "Transcription completed:" "$LOG" 2>/dev/null | grep -v "confidence: 0.1)" | sed 's/.*confidence: \([0-9.]*\)).*/\1/' | awk '{sum+=$1; count++} END {if(count>0) printf "%.1f%%", sum/count*100; else print "N/A"}')

  echo "  Total words: $total_words"
  echo "  Transcriptions: $total_count"
  echo "  Avg confidence: $avg_confidence"

  exit 0
}

# Handle command line arguments
case "${1:-}" in
  reset)
    manual_reset "${2:-}"
    ;;
  status)
    show_status
    ;;
  stats)
    # Save today's stats first
    save_daily_stats

    echo "FluidVoice Stats"
    echo "================"

    # Today = current log file
    today=$(date '+%Y-%m-%d')
    today_words=$(grep "^$today," "$STATS_FILE" 2>/dev/null | cut -d',' -f2 || echo 0)
    today_count=$(grep "^$today," "$STATS_FILE" 2>/dev/null | cut -d',' -f3 || echo 0)

    # Last 7 days
    week_words=0
    week_count=0
    for i in $(seq 0 6); do
      day=$(date -v-${i}d '+%Y-%m-%d')
      day_data=$(grep "^$day," "$STATS_FILE" 2>/dev/null)
      if [ -n "$day_data" ]; then
        w=$(echo "$day_data" | cut -d',' -f2)
        c=$(echo "$day_data" | cut -d',' -f3)
        week_words=$((week_words + w))
        week_count=$((week_count + c))
      fi
    done

    # Last 30 days
    month_words=0
    month_count=0
    for i in $(seq 0 29); do
      day=$(date -v-${i}d '+%Y-%m-%d')
      day_data=$(grep "^$day," "$STATS_FILE" 2>/dev/null)
      if [ -n "$day_data" ]; then
        w=$(echo "$day_data" | cut -d',' -f2)
        c=$(echo "$day_data" | cut -d',' -f3)
        month_words=$((month_words + w))
        month_count=$((month_count + c))
      fi
    done

    # All time from stats file
    all_words=$(tail -n +2 "$STATS_FILE" 2>/dev/null | awk -F',' '{sum+=$2} END {print sum+0}')
    all_count=$(tail -n +2 "$STATS_FILE" 2>/dev/null | awk -F',' '{sum+=$3} END {print sum+0}')

    echo ""
    printf "  %-10s %6d words  (%d transcriptions)\n" "Today:" "${today_words:-0}" "${today_count:-0}"
    printf "  %-10s %6d words  (%d transcriptions)\n" "Week:" "$week_words" "$week_count"
    printf "  %-10s %6d words  (%d transcriptions)\n" "Month:" "$month_words" "$month_count"
    printf "  %-10s %6d words  (%d transcriptions)\n" "All time:" "$all_words" "$all_count"

    # Reset stats
    long_press_resets=$(grep -c "long_press_signal" "$FAILURE_LOG" 2>/dev/null) || long_press_resets=0
    manual_resets=$(grep -c "MANUAL OVERRIDE" "$FAILURE_LOG" 2>/dev/null) || manual_resets=0

    echo ""
    echo "Resets:"
    echo "  Long press:    $long_press_resets"
    echo "  Manual:        $manual_resets"
    echo ""
    exit 0
    ;;
  help|--help|-h)
    echo "Usage: fluid-monitor.sh [command] [args]"
    echo ""
    echo "Commands:"
    echo "  (none)         Run the monitor"
    echo "  reset [reason] Manual reset, logs as override"
    echo "  status         Show current status"
    echo "  stats [days]   Show transcription stats (default: 7 days)"
    exit 0
    ;;
esac

# Log failure with context for later analysis
log_failure() {
  local failure_type="$1"
  local trigger_line="$2"

  {
    echo "========================================"
    echo "FAILURE DETECTED: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Type: $failure_type"
    echo "Consecutive failures: $fail_count"
    echo "Audio device: $(SwitchAudioSource -t input -c 2>/dev/null || echo 'unknown')"
    echo "----------------------------------------"
    echo "Trigger line:"
    echo "  $trigger_line"
    echo "----------------------------------------"
    echo "Context (last 10 lines from Fluid log):"
    tail -10 "$LOG" | sed 's/^/  /'
    echo "========================================"
    echo ""
  } >> "$FAILURE_LOG"
}

# Log when reset is triggered
log_reset() {
  local action="$1"
  {
    echo ">>> RESET TRIGGERED: $(date '+%Y-%m-%d %H:%M:%S')"
    echo ">>> Action: $action"
    echo ""
  } >> "$FAILURE_LOG"
}

reset_audio() {
  now=$(date +%s)
  # Don't reset more than once per 30 seconds
  if (( now - last_reset < 30 )); then
    return
  fi
  last_reset=$now

  echo "[$(date '+%H:%M:%S')] Resetting audio input..."
  notify "Auto-resetting audio input..."

  # Method 1: Toggle default input device via SwitchAudioSource (if installed)
  if command -v SwitchAudioSource &>/dev/null; then
    current=$(SwitchAudioSource -t input -c)
    # Get list of input devices and pick a different one temporarily
    other=$(SwitchAudioSource -t input -a | grep -v "$current" | head -1)
    if [ -n "$other" ]; then
      SwitchAudioSource -t input -s "$other" 2>/dev/null
      sleep 0.5
      SwitchAudioSource -t input -s "$current" 2>/dev/null
      echo "[$(date '+%H:%M:%S')] Toggled: $current -> $other -> $current"
      notify "Audio reset complete"
      return
    fi
  fi

  # Method 2: Restart FluidVoice app (fallback)
  echo "[$(date '+%H:%M:%S')] Restarting FluidVoice..."
  osascript -e 'quit app "FluidVoice"' 2>/dev/null
  sleep 1
  open -a "FluidVoice"
  notify "FluidVoice restarted"
}

# Ensure FluidVoice is running
ensure_fluidvoice() {
  if ! pgrep -x "FluidVoice" >/dev/null; then
    echo "[$(date '+%H:%M:%S')] FluidVoice not running, starting it..."
    notify "Starting FluidVoice..."
    open -a "FluidVoice"
    sleep 3
  fi
}

LONG_PRESS_SECONDS=10  # Hold for 10+ seconds to trigger reset

echo "Fluid Monitor started at $(date)"
echo "Watching: $LOG"
echo "Long press reset: ${LONG_PRESS_SECONDS}+ seconds"
echo "---"

# Check FluidVoice is running at startup
ensure_fluidvoice

last_duration=0

tail -F "$LOG" 2>/dev/null | while read line; do
  # Capture duration from "Starting transcription with X samples (Y seconds)"
  if echo "$line" | grep -q "Starting transcription with"; then
    last_duration=$(echo "$line" | sed -n 's/.*(\([0-9.]*\) seconds).*/\1/p')
    last_duration=${last_duration:-0}
  fi

  # Detect empty transcription - check if it was a long press (intentional reset signal)
  if echo "$line" | grep -q "Transcription completed: '' (confidence: 0.1)"; then
    duration_int=${last_duration%.*}  # Remove decimal
    duration_int=${duration_int:-0}

    if [ "$duration_int" -ge "$LONG_PRESS_SECONDS" ] 2>/dev/null; then
      echo "[$(date '+%H:%M:%S')] Long press detected (${last_duration}s) - triggering reset"
      log_reset "long_press_signal (${last_duration}s)"
      reset_audio
    fi
  fi
done
