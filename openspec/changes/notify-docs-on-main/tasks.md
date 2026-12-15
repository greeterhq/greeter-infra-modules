# Tasks

## 1. Failing tests

- [x] 1.1 Add `policy/tests/the-dispatch-key-is-scoped-to-the-notify-docs-job_test.rego` with `test_key_in_another_job_is_denied`, `test_key_in_another_workflow_is_denied`, `test_key_in_workflow_level_env_is_denied`, `test_key_in_the_notify_docs_job_is_allowed`, `test_key_elsewhere_in_the_notify_docs_job_is_denied` and `test_notify_docs_reachable_from_a_pull_request_is_denied` (include an `if` of `always()`). Verify `conftest verify --policy policy` fails because the denials are missing, not with a syntax error.
- [x] 1.2 Add `tests/scripts/the-dispatch-key-is-scoped-to-the-notify-docs-job_test.rb` with `test_yaml_workflows_are_checked`: `bin/check` globs `*.yml` and `*.yaml` and passes the same list to the workflow policy and to `bin/check-action-pins`. Verify it fails because `bin/check` globs `*.yml` only.
- [x] 1.3 Add `tests/scripts/notify-docs-job-sends-docs-refresh_test.rb` (minitest, same layout as the existing script tests) with `test_job_is_gated_and_has_no_token_permissions`, `test_token_is_minted_for_greeter_docs_only`, `test_dispatch_carries_the_repo_name_and_the_token_only_as_gh_token` and `test_job_has_only_the_token_step_and_the_dispatch_step`. Verify it fails because `ci.yml` has no `Notify docs` job.
- [x] 1.4 Add `tests/scripts/ci-runs-weekly_test.rb` with `test_weekly_schedule_trigger` and `test_existing_triggers_are_kept`. Verify the first fails because `ci.yml` has no `schedule`, and the second passes.
- [x] 1.5 Make the test for the scenario "CI uploads the trace on push to main" go red for the new gate. The existing `test_ci_uploads_the_trace_on_push_to_main` in `tests/scripts/test-results-are-traced-to-openspec-scenarios_test.rb` checks the gate with `assert_includes` for `github.event_name == 'push'` and `github.ref == 'refs/heads/main'`. Those substrings are still in the new gate, so it passes before and after the change and cannot be the failing test. It needs `assert_equal` against `github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')`. That file is under `tests/`, so it needs your approval to edit. Do not edit it without that. Verify the strengthened test fails on the current `ci.yml`.

## 2. Implementation

- [ ] 2.1 Add the `dispatch key` rules to `policy/workflow.rego`: deny the key outside the token step's `with.private-key` in the `Notify docs` job of `ci.yml`, and deny a `Notify docs` job whose `if` is not the exact expression. Verify `conftest verify --policy policy` passes the tests from 1.1 and every existing test.
- [ ] 2.2 Change `bin/check` to glob `.github/workflows/*.yml` and `*.yaml` for the workflow policy and for `bin/check-action-pins`. Verify the test from 1.2 passes.
- [ ] 2.3 Add `schedule: - cron: '43 6 * * 1'` to `on:` in `.github/workflows/ci.yml`. Verify `test_weekly_schedule_trigger` passes.
- [ ] 2.4 Change the `if` of the `Upload repo trace` step in `.github/workflows/ci.yml` to `github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')`. Verify the test from 1.5 passes.
- [ ] 2.5 Add the `Notify docs` job to `.github/workflows/ci.yml`: `needs: [quality-gates, openspec]`, the `if` from greeter-http, `runs-on: ubuntu-24.04`, `permissions: {}`, the pinned token step and the `gh api` step, with the same header comment style as greeter-http. Verify the tests from 1.3 pass.
- [ ] 2.6 Run `conftest test --policy policy --combine --namespace workflow .github/workflows/*.yml`. Verify no denial, and list in the summary each existing `workflow.rego` rule that applied to the job (see design.md).

## 3. Security

- [ ] 3.1 Check that `DISPATCH_APP_PRIVATE_KEY` appears in `.github/workflows/` only as the token step's `with.private-key`, and that `GH_TOKEN` is the only place the token output is used. Verify with `grep -rn DISPATCH_APP_PRIVATE_KEY .github` and `grep -rn "app-token.outputs" .github`.
- [ ] 3.2 Check that the `gh api` step's `run` script contains no `${{`, and that the job has `permissions: {}`. Verify with the tests from 1.3 and a manual read.
- [ ] 3.3 Check that `Notify docs` has only the two steps and no `skip-token-revoke`. Verify with `test_job_has_only_the_token_step_and_the_dispatch_step`.
- [ ] 3.4 Check that `bin/check-action-pins` exits 0 on the new action line. Do not run `pinact`.
- [ ] 3.5 Confirm no repository secret, variable or App setting was changed. They are the owner's task: `DISPATCH_APP_PRIVATE_KEY`, `DISPATCH_APP_CLIENT_ID`, and the App's access to `greeter-docs`.

## 4. Verification

- [ ] 4.1 Run `bin/check`. Verify it exits 0, including `bin/trace-check` for every new scenario.
- [ ] 4.2 Run `openspec validate --all --strict`. Verify it exits 0, with no requirement description over 500 characters.
