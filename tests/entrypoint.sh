#!/usr/bin/env bash
# Offline smoke test: substitute SteamCMD and the game server with local fixtures.
set -euo pipefail

project=$(cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

mkdir -p "$tmp/assets" "$tmp/bootstrap/linux32"
cp "$project"/docker/{entrypoint.sh,serversettings.xml} "$tmp/assets/"
export BAROTRAUMA_DATA_DIR="$tmp/data volume"
export STEAM_ARGS="$tmp/update.args"

cat > "$tmp/bootstrap/steamcmd.sh" <<'STEAMCMD'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$@" >> "$STEAM_ARGS"
if [[ ${MOCK_FAIL:-0} == 1 ]]; then exit 2; fi
while [[ "$1" != +force_install_dir ]]; do shift; done
server_dir=$2
mkdir -p "$(dirname "$0")/linux64"
touch "$(dirname "$0")/linux64/steamclient.so"
cat > "$server_dir/DedicatedServer" <<'SERVER'
#!/usr/bin/env bash
set -eu
test "$1" = -simpleio
test -r serversettings.xml
test -L "$HOME/.steam/sdk64/steamclient.so"
test -d "$XDG_DATA_HOME"
echo 'Server started'
SERVER
chmod +x "$server_dir/DedicatedServer"
STEAMCMD

touch "$tmp/bootstrap/linux32/steamcmd"
chmod +x "$tmp/bootstrap/steamcmd.sh" "$tmp/bootstrap/linux32/steamcmd"
tar -czf "$tmp/assets/steamcmd_linux.tar.gz" -C "$tmp/bootstrap" .

run() { bash "$tmp/assets/entrypoint.sh" -simpleio; }
export AUTO_UPDATE=0 STEAM_VALIDATE=0

# Install even if automatic updates are disabled.
run | grep -Fx 'Server started'
grep -Fx "$BAROTRAUMA_DATA_DIR/server" "$STEAM_ARGS"
grep -Fx '1026340' "$STEAM_ARGS"
cfg="$BAROTRAUMA_DATA_DIR/server/serversettings.xml"
cmp "$tmp/assets/serversettings.xml" "$cfg"

# Reuse the installed server and preserve its configuration on restart.
printf '\n<!-- local settings -->\n' >> "$cfg"
rm "$STEAM_ARGS"
run | grep -Fx 'Server started'
test ! -e "$STEAM_ARGS"
grep -Fx '<!-- local settings -->' "$cfg"

# Validation overrides AUTO_UPDATE=0, and failures abort startup.
STEAM_VALIDATE=1 run | grep -Fx 'Server started'
grep -Fx 'validate' "$STEAM_ARGS"
if AUTO_UPDATE=1 MOCK_FAIL=1 run > "$tmp/failure.log" 2>&1; then
    echo 'Expected SteamCMD failure to abort startup.' >&2
    exit 1
fi
grep -F 'ERROR: SteamCMD failed.' "$tmp/failure.log"
if grep -Fq 'Server started' "$tmp/failure.log"; then
    echo 'Server started after a failed SteamCMD update.' >&2
    exit 1
fi
echo 'Entrypoint smoke test passed.'
