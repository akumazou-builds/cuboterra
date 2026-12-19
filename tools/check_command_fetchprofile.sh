#!/usr/bin/env bash
set -euo pipefail
umask 077
here="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)"
project="${PROFILE_QA_PROJECT:-$(CDPATH= cd -- "$here/.." && pwd -P)}"
run="$(mktemp -d /tmp/cuboterra-profile-qa.XXXXXX)"
mkdir -p "$run/config"
XDG_DATA_HOME="$run" XDG_CONFIG_HOME="$run/config" timeout 70 "${GODOT:-godot}" --headless --path "$project" --script "$here/check_command_fetchprofile.gd" 2>&1 | tee "$run/qa.log"
echo "Profile QA: $run"
