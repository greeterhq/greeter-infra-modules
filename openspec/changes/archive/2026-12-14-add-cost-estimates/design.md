## Context

CI today is `.github/workflows/ci.yml` only. `policy/workflow.rego` (run by `conftest test --combine --namespace workflow`) enforces: workflow-level `permissions` exactly `contents: read`, no `id-token: write`, no `aws-actions/configure-aws-credentials`, no secret whose name contains `AWS`, and `persist-credentials: false` on every checkout. `bin/check-action-pins` requires full-SHA pins with an exact `vX.Y.Z` comment. Those rules already cover `cost.yml`; this change adds rules specific to it.

## Decisions

- **Separate workflow file.** `cost.yml` has its own triggers (`closed` must run) and the only `pull-requests: write` grant. Workflow-level `permissions` stay `contents: read`; the job adds `pull-requests: write` at job level, so the existing top-level rule still passes.
- **Two checkouts.** Base SHA to `base/`, head SHA (`github.event.pull_request.head.sha`) to `head/`, both `persist-credentials: false` and `if: github.event.action != 'closed'`. Assumption: "PR head" means the head SHA, not the merge ref, so the estimate compares exactly the commits under review.
- **Diff runs on close.** The diff step is not skipped when the action is `closed`, because the v2 action uses that event to mark the PR merged or closed in the Infracost dashboard. With no checkouts on close, `base/` and `head/` are absent; the action handles this on its own.
- **Empty-token handling.** The `secrets` context is not available in `if:`, so a `Check token` step sets `env: HAS_TOKEN: ${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN != '' }}`, writes `enabled=true|false` to `$GITHUB_OUTPUT`, and prints `::notice::` when empty. The diff step has `if: steps.<id>.outputs.enabled == 'true'`. The step `env` only holds a boolean, never the token value. Fork and Dependabot pull requests get no secrets, so the job passes with a notice.
- **Token only through `api-key`.** The diff step gets `api-key: ${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}`. The policy denies the secret in workflow-level or job-level `env`.
- **Pin.** `infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17 # v5.0.2` with `version: sha256:ee7fa104b8e611ee7950bff2b933b41f9a142f75e1cb72d5f521cc96be3de967` (`ghcr.io/infracost/ci` 2.1.15). Not `infracost/actions/setup` (legacy v0.10).
- **Policy changes in `policy/workflow.rego`** (same `deny` style, messages name the file):
  - deny `pull-requests: write` in any job not named `Cost estimate`;
  - deny a `Cost estimate` job whose permissions are not exactly `contents: read` and `pull-requests: write`;
  - deny any `INFRACOST_CLI_AUTHENTICATION_TOKEN` reference outside the `Cost estimate` job, and in workflow-level or job-level `env`;
  - deny `infracost/actions/setup`;
  - for `cost.yml`, deny triggers, checkout, diff-step and pin deviations from the scenarios.
- **Modified requirement.** "CI has no AWS access" is the only requirement in `module-quality-gates` that restricts which secrets a workflow may reference (it denies names containing `AWS`). The Infracost token does not contain `AWS`, so it would already pass that check; the modification makes the exception explicit and limits the token to the `Cost estimate` job. The requirement text stays under 500 characters; its four existing scenarios are kept and two are added.
- **Static `infracost.yml` at the repository root.** With no config file, Infracost auto-detects projects. Here it picked up the SAM files under `docs/inventory` and missed `examples/greeter-http`, the only place the modules are composed into a plan. A config file disables auto-detection, so a static `infracost.yml` lists exactly one project:

  ```yaml
  version: "0.3"
  projects:
    - path: examples/greeter-http
      name: greeter-http-example
      type: terraform
  ```

  The checkouts put the repository at `base/` and `head/`, so the action reads `base/infracost.yml` and `head/infracost.yml`. A new policy over `infracost.yml` (namespace `infracost`, run by `bin/check`) requires version `0.3` and exactly one project with that path and type. The new scenario "Only the greeter-http example is costed" is covered by a test in the requirement's existing test file.
- **First pull request compares unlike projects.** The base branch of the first pull request has no `infracost.yml`, so its comment compares auto-detected base projects with the single head project, and the diff can look wrong. Later pull requests compare like with like because both sides have the file.
- **Not a required check.** Branch protection is not changed. The job succeeds without a token so it never blocks fork or Dependabot pull requests.

## Security considerations

Review of the planned workflow, policy and specs. S1 to S6 need code and are tasks in `tasks.md`; S7 to S9 are accepted risks or operational notes.

- **S1: `pull_request_target` (needs code).** The job holds a secret and `pull-requests: write` and reads PR content. Under `pull_request`, fork and Dependabot runs get no secrets and a read-only token. Under `pull_request_target` they would get both while checking out untrusted code. Policy now denies `pull_request_target` in every workflow.
- **S2: Token exception is scoped by job name only (needs code).** A job named `Cost estimate` in another workflow would pass the exception. The exception is now tied to the `Cost estimate` job in `cost.yml`, and the modified requirement and its scenarios say so.
- **S3: Secret access forms the regex misses (needs code).** `policy/workflow.rego` finds secrets with `secrets\.NAME`. `secrets['NAME']`, `toJSON(secrets)` and `secrets: inherit` bypass both the AWS rule and the token rule. Policy denies these three forms in every workflow.
- **S4: Expression injection (needs code).** Interpolating `github.event.*` values (branch name, title) into a `run` script runs attacker-controlled text in a job that holds the token. The `Check token` step takes its input from step `env`, so the `run` scripts need no expressions. Policy denies `${{ }}` in `run` scripts of the `Cost estimate` job.
- **S5: Job has no timeout (needs code).** A hung or abused run of a secret-bearing job would stay up for the 6 hour default. The job sets `timeout-minutes` and policy requires it.
- **S6: Token in unexpected places (needs code).** The existing rules allow the token in step `env` and in `with` of any step. The policy limits references in `cost.yml` to two places: the `Check token` step `env` (only as `!= ''`) and the diff step `api-key`. A reference anywhere else, including other steps' `with`, is denied.
- **S7: Untrusted code is read by a job with the token (accepted by the user).** For same-repo pull requests the job parses the PR's Terraform with the token present. Authors of same-repo PRs already have write access. The action reads files only and the job has no AWS access. Residual risk accepted.
- **S8: Third-party action and image (mitigated, accepted by the user).** The action is pinned by commit SHA and the image by digest, so a moved tag cannot change what runs. Dependabot bumps the SHA but not `version:`, so the digest must be updated by hand with the action. The policy pins both literals (`diff_uses` and `diff_digest` in `policy/workflow.rego`) and the policy tests pin them too, so a partial bump fails `bin/check` on purpose.
- **S9: Data sent to Infracost (accepted by the user).** The action sends resource types and cost estimates to Infracost Cloud, not secrets. The repository is public, so sending this resource and cost data to Infracost Cloud is accepted.

### Hand-off for a maintainer

- Create the repository secret `INFRACOST_CLI_AUTHENTICATION_TOKEN`. Until it exists the `Cost estimate` job only writes a notice and succeeds.
- Do not add `Cost estimate` as a required check.
- When bumping `infracost/actions/diff`, change the commit SHA, its `# vX.Y.Z` comment, the `version:` digest in `cost.yml`, and `diff_uses` and `diff_digest` in `policy/workflow.rego` together, then update the pinned values in the group 1 tests with the user's approval.

## Risks

- A maintainer must add the `INFRACOST_CLI_AUTHENTICATION_TOKEN` repository secret; until then the job only writes the notice.
- `pull-requests: write` on a `pull_request` trigger gives the job write access to the PR; fork PRs get a read-only token, which is why they are skipped via the empty secret.
- `closed` runs without checkouts depend on the action tolerating missing paths. Verify on the first real PR.
- The `Cost estimate` job name is part of the policy contract; renaming it requires a spec change.
