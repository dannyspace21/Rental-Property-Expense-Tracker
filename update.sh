#!/bin/sh
# ===== Update Rental Tracker to the newest version (Docker) =====
# Run it from the app's folder (the one with docker-compose.yml and data). On a NAS, over SSH:
#
#   cd /volume1/docker/YOUR_APP_FOLDER
#   curl -fsSL https://raw.githubusercontent.com/dannyspace21/Rental-Property-Expense-Tracker/main/update.sh | sudo sh
#
# What it does:
#   1. Downloads the newest version. If you already have it, it says so and stops.
#   2. Saves a copy of your data folder in data/backups/before-update-<date>.tar.gz
#   3. Copies the new version over the app's files. Your data folder and docker-compose.yml are never touched.
#   4. Rebuilds and restarts the app (docker compose up -d --build).
# The app's About page shows this command when a new version is out (More > About & what's new).
set -eu

REPO="dannyspace21/Rental-Property-Expense-Tracker"
BRANCH="${BRANCH:-main}"

say() { printf '\n==> %s\n' "$1"; }
fail() { printf '\nUpdate stopped: %s\n' "$1" >&2; exit 1; }

# Everything runs inside main, so the whole script is read before anything starts (safe with curl | sh)
main() {
  [ -f docker-compose.yml ] || [ -f compose.yaml ] || [ -f docker-compose.yaml ] || \
    fail "there's no docker-compose.yml here. cd into the app's folder first, then run this again."

  # docker compose (new) or docker-compose (old)
  if docker compose version >/dev/null 2>&1; then COMPOSE="docker compose"
  elif command -v docker-compose >/dev/null 2>&1; then COMPOSE="docker-compose"
  else fail "Docker Compose wasn't found. Is Docker installed and running? (On a NAS, run this with sudo.)"; fi

  # 1. Download the newest version
  say "Downloading the newest version"
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  url="https://github.com/$REPO/archive/refs/heads/$BRANCH.tar.gz"
  if command -v curl >/dev/null 2>&1; then curl -fsSL "$url" -o "$tmp/app.tar.gz"
  elif command -v wget >/dev/null 2>&1; then wget -qO "$tmp/app.tar.gz" "$url"
  else fail "neither curl nor wget is installed."; fi
  mkdir "$tmp/new"
  tar -xzf "$tmp/app.tar.gz" -C "$tmp/new" --strip-components=1
  [ -f "$tmp/new/app.py" ] || fail "the download didn't look right. Nothing was changed."

  # Already up to date? (run with FORCE=1 to rebuild anyway)
  have=$(sed -n 's/^APP_VERSION = "\(.*\)"/\1/p' app.py 2>/dev/null || true)
  new=$(sed -n 's/^APP_VERSION = "\(.*\)"/\1/p' "$tmp/new/app.py")
  if [ -n "$have" ] && [ "$have" = "$new" ] && [ "${FORCE:-0}" != "1" ]; then
    say "You're already on the newest version ($have). Nothing to do."
    echo "To rebuild anyway, run it again with FORCE=1 in front of sh, e.g. ... | sudo FORCE=1 sh"
    return 0
  fi
  if [ -n "$have" ]; then echo "Updating from version $have to $new"; fi

  # 2. Back up the data folder
  if [ -d data ]; then
    say "Backing up your data"
    mkdir -p data/backups
    stamp=$(date +%Y-%m-%d-%H%M%S)
    tar -czf "data/backups/before-update-$stamp.tar.gz" --exclude=./backups -C data .
    echo "Saved data/backups/before-update-$stamp.tar.gz"
  fi

  # 3. Copy the new files in, keeping your data and your own compose / settings files
  say "Copying in the new files (keeping data and docker-compose.yml)"
  (cd "$tmp/new" && tar -cf - --exclude=./data --exclude=./docker-compose.yml --exclude=./compose.yaml \
     --exclude=./docker-compose.yaml --exclude=./rental-tracker.env .) | tar -xf -

  # 4. Rebuild and restart
  say "Rebuilding and restarting the app (this can take a few minutes)"
  $COMPOSE up -d --build

  version=$(sed -n 's/^APP_VERSION = "\(.*\)"/\1/p' app.py)
  say "Done. Rental Tracker is now on version ${version:-?}. The number shows at the bottom of every screen."
}

main "$@"
