## 1. Failing rego tests (policy/tests)

Each file starts as red for the right reason (the rule or `cost.yml` does not exist yet, so an `assert`/`deny` expectation fails), never a syntax error. Test names are `test_<scenario_slug_with_underscores>`. Do not edit existing tests to make them pass; new tests go in new files, except the two new scenarios of the modified requirement.

- [x] 1.1 `policy/tests/cost-workflow-comments-on-pull-requests_test.rego`: `test_workflow_triggers_on_pull_request_events`, `test_base_and_head_are_checked_out_side_by_side`, `test_checkouts_are_skipped_on_close`, `test_diff_compares_base_and_head`, `test_diff_still_runs_when_the_pull_request_is_closed`
- [x] 1.2 `policy/tests/cost-job-has-least-privilege_test.rego`: `test_cost_job_permissions_are_exact`, `test_other_jobs_cannot_write_pull_requests`, `test_cost_job_has_no_aws_access`
- [x] 1.3 `policy/tests/cost-job-skips-without-a-token_test.rego`: `test_empty_token_writes_a_notice_and_skips_the_diff`, `test_diff_step_is_gated_on_the_token_check`
- [x] 1.4 `policy/tests/infracost-action-is-pinned-and-token-is-scoped_test.rego`: `test_action_is_pinned_by_sha_and_image_digest`, `test_token_reaches_the_action_through_api_key`, `test_token_in_a_job_level_env_is_denied`, `test_legacy_setup_action_is_denied`
- [x] 1.5 Append to `policy/tests/ci-has-no-aws-access_test.rego`: `test_infracost_token_in_the_cost_job_is_allowed`, `test_infracost_token_outside_the_cost_job_is_denied`
- [x] 1.6 Security tests (S1 to S6), in the same files as their requirement: in `cost-job-has-least-privilege_test.rego` add `test_cost_job_has_a_timeout`, `test_pull_request_target_trigger_is_denied`, `test_expressions_in_run_scripts_are_denied`; in `infracost-action-is-pinned-and-token-is-scoped_test.rego` add `test_bulk_secret_access_is_denied` (cover `secrets: inherit`, `secrets['X']` and `toJSON(secrets)`) and `test_token_in_any_other_place_is_denied` (S6)
- [x] 1.7 In `ci-has-no-aws-access_test.rego`, make the token-outside-the-cost-job test also cover a job named `Cost estimate` in a workflow other than `cost.yml` (S2)
- [x] 1.8 Run `conftest verify --policy policy` and show each new test failing for the right reason
- [ ] 1.9 Add one failing rego test, `test_only_the_greeter_http_example_is_costed`, to `policy/tests/cost-workflow-comments-on-pull-requests_test.rego`, against a new `infracost` package (conftest policy over `infracost.yml`, input shape `{version, projects}`). A compliant fixture (version `"0.3"`, one project with path `examples/greeter-http`, name `greeter-http-example`, type `terraform`) gets no denial. Deny fixtures: a wrong version, no projects, two projects, a different path, a different type. Each denial must name `infracost.yml` and carry a phrase no existing rule produces. Show it red because the `infracost` policy does not exist

## 2. Implementation

- [x] 2.1 Extend `policy/workflow.rego` (and its header comment) with the rules in design.md until the group 1 tests pass
- [x] 2.2 Add `.github/workflows/cost.yml`: `pull_request` types `opened`, `synchronize`, `reopened`, `closed`; workflow `permissions: contents: read`; job `Cost estimate` with job permissions `contents: read` and `pull-requests: write`
- [x] 2.3 Add the base checkout (`ref` base SHA, `path: base`) and head checkout (`ref` head SHA, `path: head`), both `persist-credentials: false` and `if: github.event.action != 'closed'`, pinned like `ci.yml`
- [x] 2.4 Add the `Check token` step (step-level `env` with `secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN != ''`, `::notice::` when empty, `enabled` output)
- [x] 2.5 Add the diff step: `infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17 # v5.0.2`, `version: sha256:ee7fa104b8e611ee7950bff2b933b41f9a142f75e1cb72d5f521cc96be3de967`, `base-path: base`, `head-path: head`, `api-key` from the secret, gated on the token check output
- [x] 2.6 Security rules in `policy/workflow.rego`: deny `pull_request_target` (S1); scope the token exception to the `Cost estimate` job of `cost.yml` (S2); deny `secrets: inherit`, `secrets[` and `toJSON(secrets)` (S3); deny `${{ }}` in `run` scripts of the `Cost estimate` job (S4); require `timeout-minutes` on that job (S5); deny any token reference in `cost.yml` outside the `Check token` step `env` and the diff step `api-key` (S6)
- [x] 2.7 Set `timeout-minutes` (for example 10) on the `Cost estimate` job in `cost.yml` and keep every `run` script free of `${{ }}` expressions
- [x] 2.8 Confirm `bin/check` plan includes `cost.yml` in the workflow policy run and that `bin/trace-check` now passes for this change's scenarios
- [ ] 2.9 Add `infracost.yml` at the repository root with `version: "0.3"` and one project: `path: examples/greeter-http`, `name: greeter-http-example`, `type: terraform`
- [ ] 2.10 Add `policy/infracost.rego` (package `infracost`) so the task 1.9 test passes
- [ ] 2.11 In bin/check, add a second command to the existing conftest step, conftest test --policy policy --namespace infracost infracost.yml, without adding a new step header. Make sure the workflow conftest command does not evaluate the infracost namespace and the infracost command does not evaluate the workflow rules. Do not change the 'Steps run in the documented order' scenario or anything under tests/.

## 3. Security

- [x] 3.1 Confirm `INFRACOST_CLI_AUTHENTICATION_TOKEN` appears only in the `Check token` step `env` (as a comparison) and the diff step `api-key`, never in workflow-level or job-level `env`
- [x] 3.2 Confirm `cost.yml` has no `id-token` permission, no AWS credentials action and no AWS-named secret
- [x] 3.3 Confirm no other job in `.github/workflows/` has `pull-requests: write`
- [x] 3.4 Confirm `infracost/actions/setup` is not used anywhere
- [x] 3.5 Confirm both checkouts set `persist-credentials: false` and that no step runs code from `head/` with the write token (the action only reads Terraform files)
- [x] 3.6 Confirm no workflow uses `pull_request_target`, `secrets: inherit` or bracket access to `secrets` (S1, S3)
- [x] 3.7 Hand-off note for a maintainer: confirm the data sent to Infracost Cloud is acceptable (S9), and update the action SHA and the `version:` digest together on any bump (S8)
- [x] 3.8 Hand-off note for a maintainer: create the `INFRACOST_CLI_AUTHENTICATION_TOKEN` repository secret; do not add the job as a required check

## 4. Verification

- [x] 4.1 `bin/check` exits 0
- [x] 4.2 `openspec validate --all --strict` exits 0
