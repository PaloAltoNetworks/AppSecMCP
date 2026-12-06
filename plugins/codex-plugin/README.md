# Cortex AppSec for OpenAI Codex

Brings Palo Alto Networks Cortex AppSec into Codex (CLI, IDE extension and ChatGPT desktop
app) on macOS, Linux and Windows:

- **MCP tools**: `get_security_context_plan` (your organization's secure-coding rules) and
  `enrich_packages` (malicious and typosquatted package detection).
- **Edit-scan hooks**: every file Codex edits is scanned by `cortexcli` for secrets and
  vulnerable dependencies before it's written, and for IaC misconfigurations after.
  Findings are reported to you and the agent; edits are never blocked.

## Requirements

- Codex CLI: `npm install -g @openai/codex`, then `codex login`
- `cortexcli` on your `PATH`, in a version that lists `codex` in
  `cortexcli code ai-hook --help`
- A Cortex API key with AppSec permissions (**Settings → Configurations → API Keys**)

## 1. Set your credentials

macOS and Linux (add to `~/.zshrc` or `~/.bashrc`):

```bash
export CORTEX_API_BASE_URL="https://api-<tenant>.xdr.us.paloaltonetworks.com"
export CORTEX_API_KEY="<api-key>"
export CORTEX_API_KEY_ID="<api-key-id>"
export CORTEX_HIDE_UPDATE_NOTICE=1
```

Windows (PowerShell, then open a new terminal):

```powershell
setx CORTEX_API_BASE_URL "https://api-<tenant>.xdr.us.paloaltonetworks.com"
setx CORTEX_API_KEY "<api-key>"
setx CORTEX_API_KEY_ID "<api-key-id>"
setx CORTEX_HIDE_UPDATE_NOTICE 1
```

`CORTEX_HIDE_UPDATE_NOTICE=1` keeps `cortexcli`'s update notice out of the hook output.

## 2. Install from a local clone

```bash
git clone https://github.com/PaloAltoNetworks/AppSecMCP.git
codex plugin marketplace add ./AppSecMCP
codex plugin add cortex-appsec@cortex-appsec-marketplace
codex plugin list
```

To install from GitHub instead, run `codex plugin marketplace add PaloAltoNetworks/AppSecMCP`.

## 3. Add the MCP server

Codex doesn't expand environment variables in a plugin's MCP URL, so add the server to
your Codex config with your tenant URL written out. The key and key ID still come from the
environment.

`~/.codex/config.toml` (Windows: `%USERPROFILE%\.codex\config.toml`):

```toml
[mcp_servers.cortex-appsec]
url = "https://api-<tenant>.xdr.us.paloaltonetworks.com/public_api/appsec/v1/stream/mcp"
env_http_headers = { "Authorization" = "CORTEX_API_KEY", "x-xdr-auth-id" = "CORTEX_API_KEY_ID" }
```

## 4. Verify

Start `codex` from a terminal where the variables are set, then:

- `/mcp`: `cortex-appsec` lists `get_security_context_plan` and `enrich_packages`.
- `/hooks`: trust both `cortex-appsec` hooks. Codex skips hooks you haven't trusted.
- Ask Codex to create a file containing a fake API token. You should see a Cortex AppSec
  warning.

## Update and uninstall

```bash
codex plugin marketplace upgrade cortex-appsec-marketplace
codex plugin remove cortex-appsec@cortex-appsec-marketplace
```

Restart Codex after updating, and trust the hooks again if they changed.

## Troubleshooting

| Symptom | Check |
|---|---|
| `/mcp` shows HTTP 401 | `CORTEX_API_KEY` and `CORTEX_API_KEY_ID` are set in the terminal Codex was started from. |
| `/mcp` shows `relative URL without a base` | The URL in `config.toml` still has a placeholder. |
| No scan on edits | The hooks are trusted in `/hooks`, and `cortexcli` is on `PATH`. Each run logs to `~/.cortexcli/logs/`. |
| A file was written without a scan | The agent used a shell command instead of a file edit. The hooks only see file edits. |
