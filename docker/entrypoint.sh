#!/usr/bin/env bash
set -euo pipefail
umask 077

die() {
    printf '[barotrauma] ERROR: %s\n' "$*" >&2
    exit 1
}

auto_update=${AUTO_UPDATE:-1}
steam_validate=${STEAM_VALIDATE:-0}
[[ "$auto_update" == 0 || "$auto_update" == 1 ]] || die 'AUTO_UPDATE must be 0 or 1.'
[[ "$steam_validate" == 0 || "$steam_validate" == 1 ]] || die 'STEAM_VALIDATE must be 0 or 1.'

assets=$(cd -- "$(dirname -- "$0")" && pwd)
data_dir=${BAROTRAUMA_DATA_DIR:-/data}
mkdir -p -- "$data_dir"
data_dir=$(cd -- "$data_dir" && pwd)
server_dir="$data_dir/server"
steamcmd_dir="$data_dir/steamcmd"
export HOME="$data_dir/home"
export XDG_DATA_HOME="$HOME/.local/share"
mkdir -p -- "$server_dir" "$steamcmd_dir" "$XDG_DATA_HOME" "$HOME/.steam/sdk64" \
    || die "Cannot write to the data volume at $data_dir (expected owner UID/GID 1000:1000)."

if [[ "$auto_update" == 1 || "$steam_validate" == 1 || ! -x "$server_dir/DedicatedServer" ]]; then
    if [[ ! -x "$steamcmd_dir/steamcmd.sh" || ! -x "$steamcmd_dir/linux32/steamcmd" ]]; then
        tar -xzf "$assets/steamcmd_linux.tar.gz" -C "$steamcmd_dir"
    fi

    update=(+@ShutdownOnFailedCommand 1 +@NoPromptForPassword 1
        +force_install_dir "$server_dir" +login anonymous +app_update 1026340)
    if [[ "$steam_validate" == 1 ]]; then
        update+=(validate)
    fi
    printf '[barotrauma] Installing or updating Steam app 1026340...\n'
    "$steamcmd_dir/steamcmd.sh" "${update[@]}" +quit </dev/null \
        || die 'SteamCMD failed. Check the SteamCMD output above.'
fi

[[ -x "$server_dir/DedicatedServer" ]] || die 'SteamCMD did not install the Linux DedicatedServer executable.'

if [[ -f "$steamcmd_dir/linux64/steamclient.so" ]]; then
    ln -sfn -- "$steamcmd_dir/linux64/steamclient.so" "$HOME/.steam/sdk64/steamclient.so"
elif [[ ! -f "$HOME/.steam/sdk64/steamclient.so" ]]; then
    printf '[barotrauma] WARNING: steamclient.so not found; Steam registration may fail.\n' >&2
fi

if [[ ! -e "$server_dir/serversettings.xml" ]]; then
    cp -- "$assets/serversettings.xml" "$server_dir/serversettings.xml"
fi

cd -- "$server_dir"
printf '[barotrauma] Starting DedicatedServer...\n'
exec ./DedicatedServer "$@"
