# Cortex AppSec for Google Antigravity

Brings Palo Alto Networks Cortex AppSec into Antigravity (App, CLI and IDE) on macOS, Linux
and Windows:

- **MCP tools**: `get_security_context_plan` (your organization's secure-coding rules) and
  `enrich_packages` (malicious and typosquatted package detection).
- **Edit-scan hooks**: every file the agent writes is scanned by `cortexcli` for secrets and
  vulnerable dependencies before it's written. If the scan finds something, the write is
  blocked and the agent is told why, so it can fix the code and try again. Written files
  are also scanned for IaC misconfigurations.
- **`cortex-appsec-fix` skill**: ask the agent to scan and fix security issues. It runs
  `cortexcli code scan` locally (no upload), fixes the findings, checks any new dependency
  versions with `enrich_packages`, and rescans until the scan is clean.

## Before you start

- **Hooks don't get the plugin's settings.** Antigravity passes the values you enter in the
  setup dialog to the MCP server only. The hooks read credentials from the environment, so
  you set them in two places (steps 1 and 2).
- **On macOS and Linux, start Antigravity from a terminal.** Sessions opened from the Dock,
  Launchpad or a desktop shortcut don't load `~/.zshrc` or `~/.bashrc`, so the hooks won't
  see your credentials. Launch it from a terminal instead: `agy` for the CLI, or
  `open -a Antigravity` on macOS for the App. On Windows, variables set with `setx` are
  picked up by any newly started app.

## Requirements

- Antigravity (`agy` for the CLI)
- `cortexcli` on your `PATH`, in a version that lists `antigravity` in
  `cortexcli code ai-hook --help`
- A Cortex API key with AppSec permissions (**Settings → Configurations → API Keys**)

## 1. Set your credentials (for the hooks)

macOS and Linux (add to `~/.zshrc` or `~/.bashrc`):

```bash
export CORTEX_API_BASE_URL="api-<tenant>.xdr.us.paloaltonetworks.com"
export CORTEX_API_KEY="<api-key>"
export CORTEX_API_KEY_ID="<api-key-id>"
export CORTEX_HIDE_UPDATE_NOTICE=1
```

Windows (PowerShell, then restart Antigravity):

```powershell
setx CORTEX_API_BASE_URL "api-<tenant>.xdr.us.paloaltonetworks.com"
setx CORTEX_API_KEY "<api-key>"
setx CORTEX_API_KEY_ID "<api-key-id>"
setx CORTEX_HIDE_UPDATE_NOTICE 1
```

`cortexcli` accepts the bare hostname, so you can use the same value you enter in step 2.
`CORTEX_HIDE_UPDATE_NOTICE=1` keeps `cortexcli`'s update notice out of the hook output.

## 2. Install from a local clone

```bash
git clone https://github.com/PaloAltoNetworks/AppSecMCP.git
agy plugin validate ./AppSecMCP/plugins/antigravity-plugin
agy plugin install ./AppSecMCP/plugins/antigravity-plugin
```

The plugin starts disabled. Enable it in `/plugin` (**Installed** tab, press `Space`) or in
the App under **Customizations → Installed**, and fill in the setup dialog:

| Field | Value |
|---|---|
| Cortex API host | Hostname only, e.g. `api-<tenant>.xdr.us.paloaltonetworks.com` (no `https://`, no trailing slash) |
| Cortex API key | Your API key |
| Cortex API key ID | Your API key ID |

You can also copy the `antigravity-plugin` folder to `~/.gemini/config/plugins/` (all
workspaces) or `.agents/plugins/` (one workspace).

## 3. Verify

- `/plugin`: `cortex-appsec` is **enabled**, with no "needs setup" warning.
- `/hooks`: the `cortex-appsec-scan` hooks are on.
- Ask the agent to create a file containing a fake API token. The write should be blocked,
  and the agent should explain the finding and offer a safer version.

## Update and uninstall

```bash
git -C AppSecMCP pull
agy plugin uninstall cortex-appsec
agy plugin install ./AppSecMCP/plugins/antigravity-plugin
```

Restart Antigravity after reinstalling, and fill in the setup dialog again if it asks.

## Troubleshooting

| Symptom | Check |
|---|---|
| Plugin shows "needs setup" | Enable it and fill in the three fields. A disabled plugin runs no hooks. |
| MCP server fails to connect | The **Cortex API host** field contains only the hostname, with no `https://`. |
| No scan on edits | The variables from step 1 are set in Antigravity's environment, and `cortexcli` on your `PATH` supports `antigravity`. Each run logs to `~/.cortexcli/logs/`. |
| IaC findings don't appear | Expected. Antigravity's post-write hook can't return messages, so IaC findings only reach the log. |
