---
name: cortex-appsec-fix
description: Find and fix security issues with Cortex AppSec. Use when the user asks to scan, secure, or fix secrets, vulnerable dependencies, or IaC misconfigurations, or when a Cortex AppSec hook reports a finding.
---

# Fix security findings with Cortex AppSec

Loop: scan, fix, rescan, until the scan is clean or only findings that need the user remain.

## 1. Scan

Scan the file or folder the user cares about (default: the repository root):

```bash
cortexcli code scan --repo-id local --directory . \
  --upload-mode no-upload --output json --output-file-path cortex-results.json --no-fail-on-crash
```

Use `--file <path>` instead of `--directory` for a single file. Wait for the scan to finish,
then read `cortex-results.json`. It holds one report object, or a list of them (one per
scanner). Each item in a report's `results.failed_checks` has `check_id`, `check_name`,
`severity`, `file_abs_path`, `file_line_range`, `guideline` and `manual_fix`. Delete the file
when you're done.

If a Cortex AppSec hook already reported findings in this session, start from those.

## 2. Fix

Work from the highest severity down:

- **Secrets**: replace the value with an environment variable or secret-manager lookup. Tell
  the user the secret must be revoked and rotated. Removing it from the code isn't enough.
- **Vulnerable dependencies**: before changing a version, call the `enrich_packages` MCP tool
  with the candidate `{name, version, packageManager}`. Never pick a package with
  `isMalicious: true`. Update the manifest, refresh the lockfile, and run the project's tests.
- **IaC**: apply the change described in `manual_fix` or `guideline`.

Don't suppress findings or delete code to make the scan pass.

## 3. Rescan

Run the scan again. Repeat until it's clean, then summarize what you fixed and what the user
still has to do (for example, rotate a leaked key).

## Setup

- `cortexcli` must be on `PATH` with `CORTEX_API_BASE_URL`, `CORTEX_API_KEY` and
  `CORTEX_API_KEY_ID` set. If the scan fails with an auth error, ask the user to set them.
- If the `enrich_packages` tool isn't available, ask the user to add the MCP server once:

  ```bash
  copilot mcp add --transport http \
    --header "Authorization: <api-key>" --header "x-xdr-auth-id: <api-key-id>" \
    cortex-appsec https://api-<tenant>.xdr.us.paloaltonetworks.com/public_api/appsec/v1/stream/mcp
  ```
