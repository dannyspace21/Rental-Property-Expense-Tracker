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

  # Use the Docker project your app already runs under, so the update replaces your container instead of
  # starting a second copy. (NAS apps like UGOS may name the project differently from the folder.)
  here=$(pwd -P); project=""; elsewhere=""
  for c in $(docker ps -aq --filter label=com.docker.compose.service=expenses 2>/dev/null); do
    dir=$(docker inspect -f '{{ index .Config.Labels "com.docker.compose.project.working_dir" }}' "$c" 2>/dev/null || true)
    if [ -n "$dir" ] && [ "$(cd "$dir" 2>/dev/null && pwd -P)" = "$here" ]; then
      project=$(docker inspect -f '{{ index .Config.Labels "com.docker.compose.project" }}' "$c" 2>/dev/null || true)
      break
    elif [ -n "$dir" ]; then elsewhere="$dir"; fi
  done
  # UGOS doesn't record the folder on the container. If exactly one Rental Tracker container exists and it has
  # no folder recorded, it's this app: reuse its project name.
  if [ -z "$project" ] && [ -z "$elsewhere" ]; then
    ids=$(docker ps -aq --filter label=com.docker.compose.service=expenses 2>/dev/null || true)
    if [ -n "$ids" ] && [ "$(echo "$ids" | wc -l)" -eq 1 ]; then
      project=$(docker inspect -f '{{ index .Config.Labels "com.docker.compose.project" }}' "$ids" 2>/dev/null || true)
    fi
  fi
  if [ -n "${COMPOSE_PROJECT_NAME:-}" ]; then project="$COMPOSE_PROJECT_NAME"; fi
  if [ -n "$project" ]; then
    COMPOSE="$COMPOSE -p $project"
    echo "Updating your existing app container (project: $project)"
  elif [ -n "$elsewhere" ]; then
    fail "your Rental Tracker runs from $elsewhere, not from this folder. Run: cd $elsewhere  and then the update command again."
  fi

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
