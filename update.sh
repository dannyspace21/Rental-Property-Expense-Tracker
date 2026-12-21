#!/bin/sh
# ===== Update Rental Tracker to the newest version (Docker) =====
# Run it from the app's folder (the one with docker-compose.yml and data). On a NAS, over SSH:
#
#   cd /volume1/docker/YOUR_APP_FOLDER
#   curl -fsSL https://raw.githubusercontent.com/dannyspace21/Rental-Property-Expense-Tracker/main/update.sh | sudo sh
#
# What it does:
#   1. Saves a copy of your data folder in data/backups/before-update-<date>.tar.gz
#   2. Downloads the newest version and copies it over the app's files.
#      Your data folder and your docker-compose.yml are never touched.
#   3. Rebuilds and restarts the app (docker compose up -d --build).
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

  # 1. Back up the data folder
  if [ -d data ]; then
    say "Backing up your data"
    mkdir -p data/backups
    stamp=$(date +%Y-%m-%d-%H%M%S)
    tar -czf "data/backups/before-update-$stamp.tar.gz" --exclude=./backups -C data .
    echo "Saved data/backups/before-update-$stamp.tar.gz"
  fi

  # 2. Download the newest version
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

  # Copy the new files in, keeping your data and your own compose / settings files
  say "Copying in the new files (keeping data and docker-compose.yml)"
  (cd "$tmp/new" && tar -cf - --exclude=./data --exclude=./docker-compose.yml --exclude=./compose.yaml \
     --exclude=./docker-compose.yaml --exclude=./rental-tracker.env .) | tar -xf -

  # 3. Rebuild and restart
  say "Rebuilding and restarting the app (this can take a few minutes)"
  $COMPOSE up -d --build

  version=$(sed -n 's/^APP_VERSION = "\(.*\)"/\1/p' app.py)
  say "Done. Rental Tracker is now on version ${version:-?}. The number shows at the bottom of every screen."
}

main "$@"
