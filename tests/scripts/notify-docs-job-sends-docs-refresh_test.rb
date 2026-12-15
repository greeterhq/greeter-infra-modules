# frozen_string_literal: true

# Requirement: Notify docs job sends docs-refresh (module-quality-gates).
# One test per scenario, named test_<scenario_slug_with_underscores>.

require 'test_helper'
require 'yaml'

class NotifyDocsJobSendsDocsRefreshTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  CI = File.join(ROOT, '.github', 'workflows', 'ci.yml')
  GATE = "github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')"
  TOKEN_ACTION = 'actions/create-github-app-token@f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc'

  def workflow
    assert File.exist?(CI), '.github/workflows/ci.yml does not exist'
    YAML.safe_load_file(CI, aliases: false)
  end

  def notify_docs(doc)
    job = (doc['jobs'] || {}).values.find { |candidate| candidate['name'] == 'Notify docs' }
    assert job, 'no job named "Notify docs" in ci.yml'
    job
  end

  def token_step(job)
    step = (job['steps'] || []).find { |candidate| candidate['uses'].to_s.start_with?('actions/create-github-app-token@') }
    assert step, 'the Notify docs job has no actions/create-github-app-token step'
    step
  end

  def expression(value)
    value.to_s.delete_prefix('${{').delete_suffix('}}').strip
  end

  def test_job_is_gated_and_has_no_token_permissions
    doc = workflow
    job = notify_docs(doc)

    needed = Array(job['needs']).map { |key| doc['jobs'].fetch(key) { flunk "needs names no job: #{key}" }['name'] }
    assert_equal ['OpenSpec', 'Quality gates'], needed.sort
    assert_equal GATE, expression(job['if'])
    assert_equal({}, job['permissions'], 'the Notify docs job must set permissions: {}')
  end

  def test_token_is_minted_for_greeter_docs_only
    step = token_step(notify_docs(workflow))

    assert_equal TOKEN_ACTION, step['uses']
    assert_match(/#{Regexp.escape(TOKEN_ACTION)}\s+# v3\.4\.0$/, File.read(CI), 'the action must keep its # v3.4.0 comment')
    assert_equal '${{ vars.DISPATCH_APP_CLIENT_ID }}', step.dig('with', 'client-id')
    assert_equal '${{ secrets.DISPATCH_APP_PRIVATE_KEY }}', step.dig('with', 'private-key')
    assert_equal 'greeterhq', step.dig('with', 'owner')
    assert_equal 'greeter-docs', step.dig('with', 'repositories')
    assert_equal 'write', step.dig('with', 'permission-contents')
  end

  def test_dispatch_carries_the_repo_name_and_the_token_only_as_gh_token
    job = notify_docs(workflow)
    token = token_step(job)
    send_step = job['steps'].find { |step| step['run'].to_s.include?('gh api') }
    assert send_step, 'the Notify docs job has no gh api step'

    run = send_step['run']
    assert_includes run, 'repos/greeterhq/greeter-docs/dispatches'
    assert_includes run, 'event_type=docs-refresh'
    assert_includes run, 'client_payload[repo]=greeter-infra-modules'
    refute_includes run, '${{', 'no expression may be interpolated into the run script'
    assert_equal({ 'GH_TOKEN' => "${{ steps.#{token['id']}.outputs.token }}" }, send_step['env'])
    others = job['steps'].reject { |step| step.equal?(send_step) }
    assert others.none? { |step| step.to_s.include?('.outputs.token') }, 'only the dispatch step may read the token output'
  end

  def test_job_has_only_the_token_step_and_the_dispatch_step
    job = notify_docs(workflow)

    assert_equal 2, job['steps'].size, 'the Notify docs job must have exactly two steps'
    assert job['steps'].first['uses'].to_s.start_with?('actions/create-github-app-token@'), 'the first step must mint the token'
    assert job['steps'].last['run'].to_s.include?('gh api'), 'the second step must send the dispatch'
    refute job['steps'].first['with'].key?('skip-token-revoke'), 'the token step must not set skip-token-revoke'
  end
end
