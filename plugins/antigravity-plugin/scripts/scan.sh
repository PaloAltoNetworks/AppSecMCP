#!/usr/bin/env bash
# Cortex AppSec edit-scan hook for Google Antigravity.
#
# Antigravity runs plugin hook commands with the plugin root as cwd, passes the
# event JSON on stdin, and reads a JSON object from stdout. A non-zero exit is
# logged and ignored (the edit goes ahead).
#
# cortexcli reads CORTEX_API_BASE_URL, CORTEX_API_KEY and CORTEX_API_KEY_ID from
# the environment, so no credential flags are passed here.
#
# Usage: scan.sh <framework> <event>
#   <framework>  "combined" (secrets + SCA) or "iac".
#   <event>      "PreToolUse" or "PostToolUse". Antigravity's stdin has no event
#                name, so cortexcli reads it from CORTEX_ANTIGRAVITY_HOOK_EVENT.

set -euo pipefail

CORTEX_HIDE_UPDATE_NOTICE=1 CORTEX_ANTIGRAVITY_HOOK_EVENT="${2:-PreToolUse}" \
  exec cortexcli code ai-hook --agent antigravity --framework "${1:-combined}"
