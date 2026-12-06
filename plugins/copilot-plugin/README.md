# Cortex AppSec for GitHub Copilot

Brings Palo Alto Networks Cortex AppSec into GitHub Copilot (Copilot CLI, the Copilot app,
and VS Code with the Copilot session target):

- **Edit-scan hooks**: every file Copilot creates or edits is scanned by `cortexcli` for
  secrets and vulnerable dependencies before it's written, and for IaC misconfigurations
  after. Findings never block the edit. You see them as soon as the scan runs, and
  post-write findings are also passed to the model.
- **MCP tools** (configured separately, see step 3): `get_security_context_plan` and
  `enrich_packages`.
- **`cortex-appsec-fix` skill**: ask the agent to scan and fix security issues. It runs
  `cortexcli code scan` locally (no upload), fixes the findings, checks any new dependency
  versions with `enrich_packages`, and rescans until the scan is clean.

## Requirements

- GitHub Copilot CLI (or VS Code with Copilot)
- `cortexcli` on your `PATH`, in a version that lists `copilot` in
  `cortexcli code ai-hook --help`
- A Cortex API key with AppSec permissions (**Settings → Configurations → API Keys**)

## 1. Set your credentials

macOS and Linux (add to `~/.zshrc` or `~/.bashrc`):

```bash
export CORTEX_API_BASE_URL="https://api-<tenant>.xdr.us.paloaltonetworks.com"
export CORTEX_API_KEY="<api-key>"
export CORTEX_API_KEY_ID="<api-key-id>"
```

Windows (PowerShell, then open a new terminal):

```powershell
setx CORTEX_API_BASE_URL "https://api-<tenant>.xdr.us.paloaltonetworks.com"
setx CORTEX_API_KEY "<api-key>"
setx CORTEX_API_KEY_ID "<api-key-id>"
```

## 2. Install from a local clone

**Copilot CLI:**

```bash
git clone https://github.com/PaloAltoNetworks/AppSecMCP.git
copilot plugin marketplace add ./AppSecMCP
copilot plugin install cortex-appsec@cortex-appsec-marketplace
copilot plugin list
```

To install from GitHub instead, run `copilot plugin marketplace add PaloAltoNetworks/AppSecMCP`.

**VS Code:** add the plugin folder to your settings, then reload the window:

```json
{
  "chat.pluginLocations": {
    "/path/to/AppSecMCP/plugins/copilot-plugin": true
  }
}
```

## 3. Add the MCP server

Copilot doesn't expand environment variables in a plugin's MCP URL, so add the server
yourself with your tenant URL written out:

```bash
copilot mcp add --transport http \
  --header "Authorization: <api-key>" \
  --header "x-xdr-auth-id: <api-key-id>" \
  cortex-appsec https://api-<tenant>.xdr.us.paloaltonetworks.com/public_api/appsec/v1/stream/mcp
```

This saves the server to `~/.copilot/mcp-config.json`. To keep the credentials out of that
file, replace the two header values there with `${CORTEX_API_KEY}` and
`${CORTEX_API_KEY_ID}`.

## 4. Verify

- `copilot plugin list`: `cortex-appsec` is installed and enabled.
- Ask Copilot to create a file containing a fake API token. You should see a Cortex AppSec
  status line before the file is written.

## Update and uninstall

Pull the latest version with `git -C AppSecMCP pull`, then reinstall the plugin. Run
`copilot plugin --help` for the update and uninstall commands in your Copilot CLI version.

## Troubleshooting

| Symptom | Check |
|---|---|
| No scan on edits | `cortexcli` is on `PATH`, and Copilot was started from a terminal with the three variables set. Each run logs to `~/.cortexcli/logs/`. |
| Scans fail only with the sandbox on | Hooks run inside Copilot's sandbox, which may block `cortexcli`'s network access. |
| MCP server fails with 401 | The header values in `~/.copilot/mcp-config.json`. |
