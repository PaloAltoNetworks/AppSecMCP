# Cortex AppSec for Google Antigravity

Brings Palo Alto Networks Cortex AppSec into Antigravity (App, CLI and IDE):

- **MCP tools**: `get_security_context_plan` (your organization's secure-coding rules) and
  `enrich_packages` (malicious and typosquatted package detection).
- **Edit-scan hooks**: every file the agent writes is scanned by `cortexcli` for secrets and
  vulnerable dependencies before it's written. If the scan finds something, the write is
  blocked and the agent is told why, so it can fix the code and try again. Written files
  are also scanned for IaC misconfigurations.

## Requirements

- Antigravity (`agy` for the CLI)
- `cortexcli` on your `PATH`, in a version that lists `antigravity` in
  `cortexcli code ai-hook --help`
- A Cortex API key with AppSec permissions (**Settings → Configurations → API Keys**)
- `bash` for the hook script (macOS and Linux)

## 1. Set your credentials

The hooks read these from the environment. Add them to `~/.zshrc` or `~/.bashrc`:

```bash
export CORTEX_API_BASE_URL="https://api-<tenant>.xdr.us.paloaltonetworks.com"
export CORTEX_API_KEY="<api-key>"
export CORTEX_API_KEY_ID="<api-key-id>"
```

Start Antigravity from that terminal, so the hooks inherit them.

## 2. Install from a local clone

```bash
git clone https://github.com/PaloAltoNetworks/AppSecMCP.git
agy plugin validate ./AppSecMCP/plugins/antigravity-plugin
agy plugin install ./AppSecMCP/plugins/antigravity-plugin
```

The plugin starts disabled. Enable it in `/plugin` (**Installed** tab, press `Space`) or in
the App under **Customizations → Installed**, and enter the same three values in the setup
dialog. These configure the MCP server.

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

Restart Antigravity after reinstalling.

## Troubleshooting

| Symptom | Check |
|---|---|
| Plugin shows "needs setup" | Enable it and fill in the three values. A disabled plugin runs no hooks. |
| No scan on edits | Antigravity was started from a terminal with the three variables set, and `which cortexcli` points to a build that supports `antigravity`. Each run logs to `~/.cortexcli/logs/`. |
| IaC findings don't appear | Expected. Antigravity's post-write hook can't return messages, so IaC findings only reach the log. |
