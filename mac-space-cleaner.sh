#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# MAC SPACE CLEANER PRO (INTERACTIVE)
# ==========================================

DRY_RUN=0
MODE=""

# ---- COLORS ----
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
ORANGE='\033[0;38;5;208m'
NC='\033[0m' # No Color

# Script directory (used to find bundled assets)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

print_banner() {
  if [ -f "$SCRIPT_DIR/assets/logo.txt" ]; then
    printf "${GREEN}\n"
    sed 's/^/ /' "$SCRIPT_DIR/assets/logo.txt"
    printf "${NC}\n"
  fi
}

log_info()    { printf "\n${BLUE}💡 %s${NC}\n" "$1"; }
log_success() { printf "${GREEN}✅ %s${NC}\n" "$1"; }
log_warn()    { printf "${YELLOW}⚠️  %s${NC}\n" "$1"; }
log_action()  { printf "${YELLOW}> %s...${NC}\n" "$1"; }

# ---- ARGS ----
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    *) ;;
  esac
done

# ---- UTILS ----
command_exists() {
  command -v "$1" >/dev/null 2>&1
}

disk_free() {
  df -k / | awk 'NR==2{print $4}'
}

human() {
  awk "BEGIN {printf \"%.2f GB\", $1/1024/1024}"
}

size_kb() {
  local target="$1"
  du -sk "$target" 2>/dev/null | awk '{print $1+0}'
}

sum_paths_kb() {
  local total=0
  local target
  local value

  for target in "$@"; do
    [ -e "$target" ] || continue
    value=$(size_kb "$target")
    total=$((total + value))
  done

  printf "%s\n" "$total"
}

print_path_preview() {
  local limit="$1"
  shift

  local count=0
  local target
  for target in "$@"; do
    [ -n "$target" ] || continue
    printf "   - %s\n" "$target"
    count=$((count + 1))
    [ "$count" -ge "$limit" ] && break
  done

  return 0
}

cleanup_paths() {
  local target
  for target in "$@"; do
    [ -e "$target" ] || continue
    run_rm_path "$target"
  done

  return 0
}

prompt_cleanup_paths() {
  local label="$1"
  local question="$2"
  shift 2

  local existing=()
  local target
  for target in "$@"; do
    [ -e "$target" ] || continue
    existing+=("$target")
  done

  if [ "${#existing[@]}" -eq 0 ]; then
    log_warn "No $label found."
    return 0
  fi

  local total_kb
  total_kb=$(sum_paths_kb "${existing[@]}")

  log_info "$label can reclaim about $(human "$total_kb")"
  print_path_preview 5 "${existing[@]}"

  if prompt_yes_no "$question"; then
    log_action "Cleaning $label"
    cleanup_paths "${existing[@]}"
  fi
}

append_if_exists() {
  local target="$1"
  local file="$2"

  [ -e "$target" ] || return 0
  printf "%s\n" "$target" >> "$file"
}

collect_glob_paths() {
  local outfile="$1"
  shift

  local pattern
  for pattern in "$@"; do
    # shellcheck disable=SC2086
    for target in $pattern; do
      [ -e "$target" ] || continue
      printf "%s\n" "$target" >> "$outfile"
    done
  done

  return 0
}

find_project_artifact_paths() {
  local outfile="$1"
  : > "$outfile"

  local workspace_roots=(
    "$HOME/projects"
    "$HOME/dev"
    "$HOME/workspace"
    "$HOME/Documents"
  )

  local root
  for root in "${workspace_roots[@]}"; do
    [ -d "$root" ] || continue
    find "$root" -mindepth 2 -maxdepth 7 -type d \
      \( \
        -name node_modules -o \
        -path '*/ios/Pods' -o \
        -path '*/ios/build' -o \
        -path '*/android/build' -o \
        -path '*/android/.gradle' -o \
        -path '*/android/app/build' -o \
        -path '*/android/app/.cxx' \
      \) -prune -print 2>/dev/null >> "$outfile"
  done

  if [ -s "$outfile" ]; then
    sort -u "$outfile" -o "$outfile"
  fi

  return 0
}

cleanup_mediaanalysisd_cache() {
  prompt_cleanup_paths \
    "macOS media analysis cache" \
    "Remove the macOS media analysis cache?" \
    "$HOME/Library/Containers/com.apple.mediaanalysisd/Data/Library/Caches"
}

cleanup_android_emulators() {
  local temp_file
  temp_file=$(mktemp)

  collect_glob_paths "$temp_file" \
    "$HOME/.android/avd/*.avd" \
    "$HOME/.android/avd/*.ini" \
    "$HOME/Library/Android/sdk/system-images/*"

  if [ ! -s "$temp_file" ]; then
    rm -f "$temp_file"
    log_warn "No Android emulators or SDK system images found."
    return 0
  fi

  local targets=()
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    targets+=("$line")
  done < "$temp_file"
  rm -f "$temp_file"

  prompt_cleanup_paths \
    "Android emulators and SDK system images" \
    "Remove Android emulators and local SDK system images?" \
    "${targets[@]}"
}

cleanup_tool_state_caches() {
  prompt_cleanup_paths \
    "Codex local session history" \
    "Remove Codex session history from ~/.codex/sessions?" \
    "$HOME/.codex/sessions"

  prompt_cleanup_paths \
    "VS Code workspace storage" \
    "Remove VS Code workspaceStorage state?" \
    "$HOME/Library/Application Support/Code/User/workspaceStorage"
}

cleanup_project_dev_bloat() {
  local temp_file
  temp_file=$(mktemp)
  find_project_artifact_paths "$temp_file"

  if [ ! -s "$temp_file" ]; then
    rm -f "$temp_file"
    log_warn "No reinstallable project artifacts found in common workspace folders."
    return 0
  fi

  local targets=()
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    targets+=("$line")
  done < "$temp_file"
  rm -f "$temp_file"

  prompt_cleanup_paths \
    "project dependency and build artifacts" \
    "Remove reinstallable project dependencies and build artifacts?" \
    "${targets[@]}"
}

prompt_yes_no() {
  read -r -p "$(printf "${RED}%s [y/N]: ${NC}" "$1")" ans
  [[ "$ans" =~ ^[yYsS]$ ]]
}

# Remove all contents from a directory (including dotfiles), without removing the directory itself.
run_rm_dir_contents() {
  local dir="$1"

  if [ ! -d "$dir" ]; then
    return 0
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    log_warn "(dry-run) Would clear: $dir"
    return 0
  fi

  # shellcheck disable=SC2035
  rm -rf "$dir"/* "$dir"/.[!.]* "$dir"/..?* 2>/dev/null || true
}

run_rm_path() {
  local target="$1"
  if [ "$DRY_RUN" -eq 0 ]; then
    rm -rf "$target" 2>/dev/null || true
  else
    log_warn "(dry-run) Would remove: $target"
  fi
}

cleanup_dirs() {
  local title="$1"
  shift

  log_action "$title"
  local dir
  for dir in "$@"; do
    run_rm_dir_contents "$dir"
  done
}

cleanup_downloads_old_files() {
  local days="$1"
  local downloads_dir="$HOME/Downloads"

  if [ ! -d "$downloads_dir" ]; then
    log_warn "$downloads_dir does not exist."
    return 0
  fi

  if ! find "$downloads_dir" -mindepth 1 -mtime +"$days" -print -quit 2>/dev/null | grep -q .; then
    log_warn "No files older than $days days found in $downloads_dir"
    return 0
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    log_warn "(dry-run) Would remove files older than $days days in $downloads_dir"
    return 0
  fi

  find "$downloads_dir" -mindepth 1 -mtime +"$days" -exec rm -rf {} + 2>/dev/null || true
}

run_deep_cleanup() {
  cleanup_dirs "Cleaning Developer Tools" \
    "$HOME/Library/Developer/Xcode/DerivedData" \
    "$HOME/Library/Developer/Xcode/iOS DeviceSupport" \
    "$HOME/.gradle/caches" \
    "$HOME/.npm/_cacache" \
    "$HOME/.cache/yarn" \
    "$HOME/Library/Caches/Yarn" \
    "$HOME/Library/pnpm/store" \
    "$HOME/.cocoapods/repos"

  if [ -d "$HOME/Library/Developer/Xcode/Archives" ] &&
      prompt_yes_no "Delete all Xcode archives? Keep release archives to diagnose crashes in published builds."; then
    run_rm_dir_contents "$HOME/Library/Developer/Xcode/Archives"
  fi

  cleanup_mediaanalysisd_cache
  cleanup_project_dev_bloat

  if command_exists brew; then
    log_action "Running Homebrew Cleanup"
    if [ "$DRY_RUN" -eq 0 ]; then
      brew cleanup -s >/dev/null 2>&1 || true
      brew autoremove >/dev/null 2>&1 || true
    else
      log_warn "(dry-run) Would run: brew cleanup -s && brew autoremove"
    fi
  fi

  if prompt_yes_no "Include Docker cleanup (stop/prune)?"; then
    clean_docker
  fi

  if prompt_yes_no "Include Photos cache cleanup (container caches)?"; then
    clean_photos
  fi

  if prompt_yes_no "Include Python/Node caches (pip/npm/yarn)?"; then
    clean_python_node
  fi

  if prompt_yes_no "Include additional system cleanup (caches, local snapshots)?"; then
    clean_system_extra
  fi

  if prompt_yes_no "Scan a custom directory for additional project artifacts?"; then
    clean_project_dirs
  fi

  if prompt_yes_no "Empty Trash?"; then
    empty_trash
  fi

  if [ -d "$HOME/Downloads" ]; then
    if find "$HOME/Downloads" -mindepth 1 -maxdepth 1 -print -quit | grep -q .; then
      if prompt_yes_no "Delete all files in your Downloads folder ($HOME/Downloads)?"; then
        log_action "Removing contents of Downloads"
        run_rm_dir_contents "$HOME/Downloads"
      fi
    else
      log_warn "No files found in $HOME/Downloads"
    fi
  else
    log_warn "$HOME/Downloads does not exist."
  fi
}

run_aggressive_cleanup() {
  log_info "Running aggressive cleanup (includes Deep)"
  run_deep_cleanup

  cleanup_android_emulators
  cleanup_tool_state_caches

  if command_exists xcrun && prompt_yes_no "Delete unavailable Xcode simulators?"; then
    log_action "Removing unavailable simulators"
    if [ "$DRY_RUN" -eq 0 ]; then
      xcrun simctl delete unavailable >/dev/null 2>&1 || true
    else
      log_warn "(dry-run) Would run: xcrun simctl delete unavailable"
    fi
  fi

  if prompt_yes_no "Clean CoreSimulator caches and devices?"; then
    cleanup_dirs "Cleaning CoreSimulator caches" \
      "$HOME/Library/Developer/CoreSimulator/Caches" \
      "$HOME/Library/Developer/CoreSimulator/Devices"
  fi

  if prompt_yes_no "Delete iPhone/iPad local backups (MobileSync)?"; then
    cleanup_dirs "Cleaning MobileSync backups" \
      "$HOME/Library/Application Support/MobileSync/Backup"
  fi

  if command_exists tmutil && prompt_yes_no "Delete all local Time Machine snapshots? (sudo required)"; then
    log_action "Removing local Time Machine snapshots"
    if [ "$DRY_RUN" -eq 0 ]; then
      local snapshots
      snapshots=$(tmutil listlocalsnapshots / 2>/dev/null | awk -F. '/com.apple.TimeMachine/ {print $4}')
      if [ -n "$snapshots" ]; then
        while IFS= read -r snap; do
          [ -n "$snap" ] || continue
          sudo tmutil deletelocalsnapshots "$snap" >/dev/null 2>&1 || true
        done <<< "$snapshots"
      else
        log_warn "No local Time Machine snapshots found."
      fi
    else
      log_warn "(dry-run) Would run: tmutil listlocalsnapshots / + sudo tmutil deletelocalsnapshots <date>"
    fi
  fi

  if prompt_yes_no "Delete old macOS update cache in /Library/Updates? (sudo required)"; then
    log_action "Cleaning macOS update cache"
    if [ "$DRY_RUN" -eq 0 ]; then
      sudo rm -rf /Library/Updates/* /Library/Updates/.[!.]* /Library/Updates/..?* >/dev/null 2>&1 || true
    else
      log_warn "(dry-run) Would clear: /Library/Updates"
    fi
  fi

  if prompt_yes_no "Delete files older than 30 days in Downloads?"; then
    log_action "Cleaning old files from Downloads"
    cleanup_downloads_old_files 30
  fi
}

empty_trash() {
  if [ "$DRY_RUN" -eq 0 ]; then
    log_action "Emptying Trash"
    rm -rf "$HOME/.Trash"/* "$HOME/.Trash"/.[!.]* "$HOME/.Trash"/..?* 2>/dev/null || true
    # Best-effort for external volumes trash
    run_rm_path "/Volumes/*/.Trashes/*"
  else
    log_warn "(dry-run) Would empty trash"
  fi
}

show_details() {
  printf "\n${BLUE}%s${NC}\n" "------------------------------------------"
  printf "   ${BLUE}CLEANING DETAILS${NC}\n"
  printf "${BLUE}%s${NC}\n" "------------------------------------------"
  printf "${GREEN}1) LIGHT CLEANUP:${NC}\n"
  printf "   - User app caches and temporary files\n"
  printf "   - System/user logs and crash reports\n"
  printf "   - QuickLook thumbnails and browser caches\n"
  printf "   - Telegram/Spotify temporary caches\n\n"

  printf "${ORANGE}2) DEEP CLEANUP (Includes Light +):${NC}\n"
  printf "   - Xcode: DerivedData, iOS Support (archives only on request)\n"
  printf "   - Dev tools: Gradle, NPM, Yarn, pnpm, Cocoapods\n"
  printf "   - macOS: mediaanalysisd cache\n"
  printf "   - Projects: node_modules, Pods, Android/iOS build artifacts\n"
  printf "   - Homebrew: old versions & downloads\n"
  printf "   - Docker: prune system & volumes\n"
  printf "   - Trash: optionally empty\n"
  printf "   - Downloads: optionally clear\n"
  printf "\n${RED}3) AGGRESSIVE CLEANUP (Includes Deep +):${NC}\n"
  printf "   - Android emulators and SDK system images\n"
  printf "   - Codex sessions and VS Code workspaceStorage\n"
  printf "   - Xcode unavailable simulators\n"
  printf "   - CoreSimulator caches/devices\n"
  printf "   - Local iPhone/iPad backups (MobileSync)\n"
  printf "   - Local Time Machine snapshots (sudo)\n"
  printf "   - macOS update cache in /Library/Updates (sudo)\n"
  printf "   - Downloads files older than 30 days\n"
  printf "${BLUE}%s${NC}\n\n" "------------------------------------------"
}

# ---- EXTRA CLEANERS ----
clean_docker() {
  if ! command -v docker &>/dev/null; then
    log_warn "Docker not installed or not in PATH; skipping Docker cleanup"
    return
  fi

  log_action "Checking Docker state"
  if [ "$DRY_RUN" -eq 1 ]; then
    log_warn "(dry-run) Would list containers, images, volumes and perform pruning"
    docker ps -a --format "table {{.ID}}\t{{.Image}}\t{{.Status}}" 2>/dev/null || true
    docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}" 2>/dev/null || true
    return
  fi

  if prompt_yes_no "Stop all running Docker containers?"; then
    docker ps -q | xargs -r docker stop || true
  fi

  if prompt_yes_no "Remove all stopped containers and dangling images (docker system prune)?"; then
    docker system prune -af || true
  fi

  if prompt_yes_no "Remove unused volumes?"; then
    docker volume prune -f || true
  fi
}

clean_photos() {
  # remove known Photos caches in user container paths (safe targets)
  log_action "Cleaning Photos caches (container caches and thumbnails)"
  run_rm_dir_contents "$HOME/Library/Containers/com.apple.Photos/Data/Library/Caches"
  run_rm_dir_contents "$HOME/Library/Containers/com.apple.ImageKit.References/Data/Library/Caches"
  run_rm_dir_contents "$HOME/Library/Caches/com.apple.Photos"
  if prompt_yes_no "Remove Photos app previews inside your Photos Library (may force regenerate)?"; then
    run_rm_dir_contents "$HOME/Pictures/Photos Library.photoslibrary/resources/previews"
  fi
}

clean_python_node() {
  log_action "Cleaning Python and Node caches"

  # Detect the executable without running a destructive command.
  local pip_cmd
  if command -v pip &>/dev/null; then
    pip_cmd=pip
  elif command -v pip3 &>/dev/null; then
    pip_cmd=pip3
  else
    pip_cmd=
  fi

  if [ -z "$pip_cmd" ]; then
    log_warn "pip not found; skipping pip cleanup"
  elif [ "$DRY_RUN" -eq 1 ]; then
    log_warn "(dry-run) Would run '$pip_cmd cache purge'"
  elif ! "$pip_cmd" cache purge; then
    log_warn "$pip_cmd cache purge failed; skipping pip cleanup"
  fi

  # npm / yarn
  if command -v npm &>/dev/null; then
    if [ "$DRY_RUN" -eq 0 ]; then
      npm cache clean --force &>/dev/null || run_rm_path "$HOME/.npm/_cacache"
    else
      log_warn "(dry-run) Would run 'npm cache clean --force' or remove ~/.npm/_cacache"
    fi
  fi

  if command -v yarn &>/dev/null; then
    if [ "$DRY_RUN" -eq 0 ]; then
      yarn cache clean --all &>/dev/null || true
    else
      log_warn "(dry-run) Would run 'yarn cache clean --all'"
    fi
  fi

  if prompt_yes_no "Search and remove common __pycache__ and .pytest_cache directories under your home (dangerous)?"; then
    if [ "$DRY_RUN" -eq 0 ]; then
      find "$HOME" -type d \( -name "__pycache__" -o -name ".pytest_cache" \) -prune -exec rm -rf {} + 2>/dev/null || true
    else
      log_warn "(dry-run) Would find and remove __pycache__ and .pytest_cache under $HOME"
    fi
  fi
}

clean_system_extra() {
  log_action "Cleaning additional system caches and local snapshots"

  # Private var folders (safe to clear cache subpaths)
  if prompt_yes_no "Clear /private/var/folders/* caches (requires sudo)?"; then
    if [ "$DRY_RUN" -eq 0 ]; then
      sudo rm -rf /private/var/folders/*/C/com.apple.Safari/* 2>/dev/null || true
      sudo rm -rf /private/var/folders/*/0/com.apple.Safari/* 2>/dev/null || true
      sudo rm -rf /private/var/folders/*/*/C/* 2>/dev/null || true
    else
      log_warn "(dry-run) Would remove selective caches under /private/var/folders"
    fi
  fi

  # System caches (requires sudo)
  if prompt_yes_no "Clear system caches in /Library/Caches (requires sudo)?"; then
    if [ "$DRY_RUN" -eq 0 ]; then
      sudo rm -rf /Library/Caches/* 2>/dev/null || true
    else
      log_warn "(dry-run) Would remove /Library/Caches/*"
    fi
  fi

  # Time Machine local snapshots
  if command -v tmutil &>/dev/null; then
    if prompt_yes_no "Remove local Time Machine snapshots? (requires sudo)"; then
      if [ "$DRY_RUN" -eq 0 ]; then
        SNAPSHOTS=$(tmutil listlocalsnapshots / 2>/dev/null | awk -F. '{print $1}' )
        for s in $SNAPSHOTS; do
          sudo tmutil deletelocalsnapshots "$s" || true
        done
      else
        log_warn "(dry-run) Would list and delete local Time Machine snapshots via tmutil"
      fi
    fi
  fi
}

clean_project_dirs() {
  log_action "Scanning projects for node_modules and common build artifacts"

  read -r -p "Base directory to scan (default: $HOME): " BASE_DIR
  BASE_DIR=${BASE_DIR:-$HOME}

  if [ ! -d "$BASE_DIR" ]; then
    log_warn "$BASE_DIR does not exist; aborting project scan"
    return
  fi

  # find common project artifact directories
  if [ "$DRY_RUN" -eq 1 ]; then
    log_warn "(dry-run) Would search for node_modules, __pycache__, .venv, .pytest_cache, dist, build under $BASE_DIR"
  fi

  find "$BASE_DIR" -type d \( -name "node_modules" -o -name "__pycache__" -o -name ".venv" -o -name ".pytest_cache" -o -name "dist" -o -name "build" \) -prune 2>/dev/null |
  while IFS= read -r dir; do
    # show relative path for readability
    rel=${dir/#$HOME/~}
    size=$(du -sh "$dir" 2>/dev/null | awk '{print $1}')
    printf "\nFound: %s (%s)\n" "$rel" "$size"
    if prompt_yes_no "Delete this folder?"; then
      run_rm_path "$dir"
    else
      log_info "Skipped $rel"
    fi
  done

  log_info "Project scan finished"
}

# =============================
# INITIAL STATE
# =============================
SPACE_BEFORE=$(disk_free)

# show ASCII banner
print_banner

# =============================
# MODE SELECTION
# =============================
while true; do
  log_info "Select cleaning mode:"
  printf "${GREEN}1) Light${NC}: Basic caches and logs\n"
  printf "${ORANGE}2) Deep${NC}: Dev tools (Xcode, Docker, Brew)\n"
  printf "${RED}3) Aggressive${NC}: Deep + snapshots/backups/updates cache\n"
  echo "4) Details: View process breakdown"
  echo "5) Cancel"
  read -r -p "Option [1-5]: " opt

  case "$opt" in
    1) MODE="LIGHT"; break ;;
    2) MODE="DEEP"; break ;;
    3) MODE="AGGRESSIVE"; break ;;
    4) show_details ;;
    5) log_info "Operation cancelled by user."; exit 0 ;;
    *) log_warn "Invalid option. Please choose 1-5." ;;
  esac
done

# =============================
# EXECUTION
# =============================
log_info "Starting $MODE cleanup..."

# --- LIGHT CLEAN ---
cleanup_dirs "Cleaning User Caches and Logs" \
  "$HOME/Library/Caches" \
  "$HOME/Library/Logs" \
  "$HOME/Library/Application Support/Telegram Desktop/tdata/user_data/cache" \
  "$HOME/Library/Application Support/Spotify/PersistentCache" \
  "$HOME/Library/Safari/Favicon Cache" \
  "$HOME/Library/Containers/com.apple.Safari/Data/Library/Caches" \
  "$HOME/Library/Caches/Google/Chrome" \
  "$HOME/Library/Caches/BraveSoftware/Brave-Browser" \
  "$HOME/Library/Caches/com.apple.QuickLook.thumbnailcache" \
  "$HOME/Library/Logs/DiagnosticReports"

# --- DEEP CLEAN ---
if [ "$MODE" = "DEEP" ]; then
  run_deep_cleanup
elif [ "$MODE" = "AGGRESSIVE" ]; then
  run_aggressive_cleanup
fi

# =============================
# FINAL REPORT
# =============================
SPACE_AFTER=$(disk_free)
FREED=$((SPACE_AFTER - SPACE_BEFORE))

printf "\n${BLUE}==========================================${NC}\n"
log_info "Cleanup Completed"
if [ "$FREED" -le 0 ]; then
  log_success "System was already clean or reclaimed space is not yet visible."
else
  log_success "Total space freed: $(human "$FREED")"
fi

log_info "Tip: Restarting your Mac can help release temporary system resources."
printf "${BLUE}==========================================${NC}\n\n"

exit 0
