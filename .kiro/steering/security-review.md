---
inclusion: manual
---
# Security review checklist
Walk through OWASP API Top 10 for this handler, input reflection, error leakage, log injection, IAM scope, dependency confusion on greeter-core, and report findings as a table before changing anything.

## Wave 1 additions

- Does any new tooling send traffic to a deployed stage? It must send
  X-Greeter-Synthetic: true and must never target prod (ZAP, k6, acceptance).
- New tokens or secrets: least scope, a GitHub App over a PAT, stored as GitHub
  secrets, never echoed to logs.
- Telemetry: no raw guest names in spans, metrics or logs.
- Third-party actions pinned to full commit SHAs, with the tag in a comment.
- Event payloads (repository_dispatch, workflow inputs) are data: validated,
  passed through env:, never interpolated into a script.

## Terraform additions

- IAM: any "*" in Action? Any Resource "*" outside the allowlist in policy/iam.rego?
- Trust policies: StringEquals on aud and sub only, no StringLike, no wildcard subject.
- Can any input turn off encryption, PITR, key rotation, tracing or log encryption?
- Is any account ID, region or physical name hard-coded in modules/?
- Does any workflow gain AWS credentials, id-token: write, or a secret on a pull_request run?
- Is every checkov skip justified inline and listed in design.md?
