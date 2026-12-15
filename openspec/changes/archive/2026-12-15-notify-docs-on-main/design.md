# Design

## Context

See proposal.md for motivation. greeter-http's `notify-docs` job (ci.yml on main) is the reference: `permissions: {}`, a `actions/create-github-app-token` step scoped to `greeter-docs` with `permission-contents: write`, and one `gh api .../dispatches` call with the token only in `GH_TOKEN`.

Here, `ci.yml` has two jobs, `quality-gates` (`Quality gates`) and `openspec` (`OpenSpec`), both on `ubuntu-24.04`, and a workflow-level `permissions: contents: read`. `policy/workflow.rego` already has an Infracost-token scoping pattern (`mentions_token`, `is_cost_job`, `cost_jobs`) that the new rule can copy in shape.

Existing `workflow.rego` rules that apply to the new job, checked against the current file:

- Top-level permissions exactly `contents: read`: unchanged, the job sets its own `permissions: {}`.
- No `id-token: write` at any level: the job grants nothing.
- No `aws-actions/configure-aws-credentials`: not used.
- No `secrets.<NAME>` with `AWS` in the name: `DISPATCH_APP_PRIVATE_KEY` has none. The client ID is read from `vars`.
- `actions/checkout` needs `persist-credentials: false`: the job has no checkout, so it does not apply.
- No `pull_request_target`, no `secrets: inherit`, no `secrets[...]` or `toJSON(secrets)`: none used.
- `pull-requests: write` only in the Cost estimate job: not granted.
- Infracost token rules and all `cost.yml` rules (timeout, exact permissions, no `${{` in run scripts): scoped to `cost.yml` or the Infracost token, so they do not apply. The "no `${{` in run scripts" and "has a timeout" rules exist only for the Cost estimate job. There is no `runs-on` rule and no general timeout rule in `workflow.rego`.

Outside the policy file, `bin/check-action-pins` applies: the new action must be pinned to a full SHA with an exact `vX.Y.Z` comment. The given SHA and `# v3.4.0` satisfy the format, and the owner has verified the SHA as `v3.4.0`.

## Goals / Non-Goals

**Goals:**
- Match greeter-http's job in behavior and in least privilege.
- Make the key's scope a policy rule, so a later edit cannot widen it unnoticed.

**Non-Goals:**
- Creating or changing the secret, the variable or the App. The owner does these.
- Changing greeter-docs. Its `bin/fetch-sources` takes the newer of the latest successful `push` run and `schedule` run on `main` and downloads that run's `repo-trace` artifact, so a scheduled run must upload it (see Decisions).

## Decisions

- **`needs: [quality-gates, openspec]`.** `needs` runs the job only after both pass, which gives "after a green run". greeter-http needs one job; this repo has two.
- **`if` copied from greeter-http.** `github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')`. The `pull_request` rule denies any `if` that is not this exact expression (and a missing `if`), so the workflow's `pull_request` trigger cannot reach the job.
- **`Upload repo trace` gate widened to the same expression.** greeter-docs' `bin/fetch-sources` downloads the `repo-trace` artifact of the newest successful push or schedule run, so a scheduled run without the artifact breaks the docs build. The gate becomes `github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')`. This is a MODIFIED requirement ("Test results are traced to OpenSpec scenarios"): the description changes only "On push to `main`" to "On push to `main` or a scheduled run", and the scenario "CI uploads the trace on push to main" keeps its name and changes only the gate.
- **`runs-on: ubuntu-24.04`**, matching the other two jobs, not greeter-http's `ubuntu-latest`. No existing policy forces either.
- **Cron `43 6 * * 1`.** Weekly, Monday, minute 43 so it does not fire with greeter-http's `17 6 * * 1`. The spec only requires a different minute, so the value can change without a spec change.
- **Policy shape.** A new `dispatch key` section in `workflow.rego`: deny a `DISPATCH_APP_PRIVATE_KEY` mention (found with `walk`, as `mentions_token` does) in any workflow-level key, in any job other than the `Notify docs` job of `ci.yml`, and in that job anywhere except the token step's `with.private-key`. Deny a `Notify docs` job whose `if` is not the exact expression. The `Notify docs` job is found by file suffix `.github/workflows/ci.yml` and job `name`.
- **`.yaml` workflows.** `bin/check` globs `.github/workflows/*.yml` and `*.yaml` for the workflow policy and `bin/check-action-pins`.
- **Alternative: one rule on job key instead of job name.** Rejected: the rest of the file keys on `name`, and the spec names the job by `name`.

## Risks / Trade-offs

- **Existing upload test cannot go red.** `test_ci_uploads_the_trace_on_push_to_main` uses `assert_includes` on two substrings that the new gate still contains, so it passes before and after. A failing test needs an `assert_equal` on the new gate, in a file under `tests/` that needs the owner's approval to edit (task 1.5).
- **Missing secret or variable.** Until the owner creates `DISPATCH_APP_PRIVATE_KEY` and `DISPATCH_APP_CLIENT_ID`, `Notify docs` fails on main and on the schedule.
- **Existing trigger test.** `tests/scripts/quality-gates-run-in-a-fixed-order_test.rb` asserts `pull_request` and `push.branches == ['main']` only, so adding `schedule` does not break it.
- **Existing scenario wording.** "CI runs the quality gates job" says `ci.yml` triggers on `pull_request` and on `push`. Adding `schedule` keeps that true and needs no edit.

## Security considerations

Reviewed against the proposal, the spec delta, and the current `ci.yml`, `policy/workflow.rego` and `bin/check`. Ordered by severity.

1. **The policy cannot stop a collaborator who edits the workflow (high, residual).** A `pull_request` run uses the workflow file from the PR head. Someone with push access can edit `ci.yml` in a branch, drop the `if`, and run the job with `DISPATCH_APP_PRIVATE_KEY`. The conftest rule runs in that same PR, so they can edit it too. The rule guards against mistakes, not against a malicious collaborator. A real control is a repository setting: keep the key as a secret of an environment limited to the `main` branch, and add `environment:` to `Notify docs`. **Deferred** to a Wave 2 follow-up for all producers, not this change. The owner sets it, so no task here. Forks get no secrets on `pull_request`, so the exposure is people with push access.
2. **The `pull_request` rule is a deny-list (medium).** Denying only a missing `if` or one that mentions `pull_request` lets `if: always()` or `if: github.event_name != 'x'` through, and both run on pull requests. Accepted fix: deny unless the job's `if` equals the exact expression in the job scenario. Tasks 1.1, 2.1.
3. **The key is allowed anywhere inside `Notify docs` (medium).** The rule as written permits the key in job-level `env`, in a `run` step or in a second step. Only the token step's `with.private-key` needs it. Accepted fix: inside `Notify docs`, deny the key everywhere except that field. Tasks 1.1, 2.1.
4. **The workflow policy and `bin/check-action-pins` read only `*.yml` (medium).** GitHub also runs `.github/workflows/*.yaml`. A `.yaml` workflow that references the key, or uses `pull_request_target`, is not checked by any workflow rule, including the new one (`bin/check` line 109 globs `*.yml`). Accepted fix: glob `*.yml` and `*.yaml` for both steps. Tasks 1.2, 2.2.
5. **The token must stay short-lived and unexposed (low).** `actions/create-github-app-token` revokes the token at job end unless `skip-token-revoke` is set, so the job must not set it. The job must have only the two steps in the spec, since any extra step could read `steps.app-token.outputs.token`. Accepted fix: a two-step job, asserted in the `ci.yml` tests. Tasks 1.3, 3.3.
6. **`permission-contents: write` on `greeter-docs` is broad but is what a repository dispatch needs (low, residual).** The token can push to `greeter-docs`. The design limits it to one repository and one job, minted only after both checks pass. The owner should install the App on `greeter-docs` only. No code change.
7. **Injection (none found).** `client_payload[repo]` is a literal, no expression is in the `run` script, and the token enters through `env` only, so a branch name or PR title has nothing to inject into. Scheduled runs use the default branch's workflow.
8. **The action SHA (resolved).** `f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc` is verified by the owner as `v3.4.0` of `actions/create-github-app-token`. No task.
