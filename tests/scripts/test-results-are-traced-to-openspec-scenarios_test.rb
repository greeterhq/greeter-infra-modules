# frozen_string_literal: true

# Requirement: Test results are traced to OpenSpec scenarios (module-quality-gates).
# One test per scenario, named test_<scenario_slug_with_underscores>.
#
# bin/repo-trace reads a results directory assembled from:
# - tests/fixtures/trace/results/terraform/kms-key.jsonl (terraform test -json lines),
# - tests/fixtures/trace/conftest-verify-report-full.txt, real conftest 0.71.1
#   `verify --report full` output captured from tests/fixtures/trace/conftest-policy,
#   copied in as conftest-verify.txt (never hand-written text),
# - tests/fixtures/trace/results/minitest.json (the tests/test_helper.rb format).
# It runs from tests/fixtures/trace/repo, which holds the .tftest.hcl source the
# terraform results point to.

require 'test_helper'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
require 'yaml'

class TestResultsAreTracedToOpenspecScenariosTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  REPO_TRACE = File.join(ROOT, 'bin', 'repo-trace')
  TRACE_CHECK = File.join(ROOT, 'bin', 'trace-check')
  CI = File.join(ROOT, '.github', 'workflows', 'ci.yml')
  FIXTURES = File.join(ROOT, 'tests', 'fixtures', 'trace')
  CONFTEST_CAPTURE = File.join(FIXTURES, 'conftest-verify-report-full.txt')
  CONFTEST_FILE = 'tests/fixtures/trace/conftest-policy/modules-contain-no-account-or-region-literals_test.rego'
  TFTEST_FILE = 'modules/kms-key/tests/key-rotation-and-key-policy.tftest.hcl'
  MINITEST_FILE = 'tests/scripts/quality-gates-run-in-a-fixed-order_test.rb'
  SHA = '0123456789abcdef0123456789abcdef01234567'

  def setup
    @tmp = Dir.mktmpdir('repo-trace')
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  def results_dir
    dir = File.join(@tmp, 'results')
    FileUtils.cp_r(File.join(FIXTURES, 'results'), dir)
    FileUtils.cp(CONFTEST_CAPTURE, File.join(dir, 'conftest-verify.txt'))
    dir
  end

  def repo_trace
    assert File.executable?(REPO_TRACE), 'bin/repo-trace does not exist or is not executable'

    output_file = File.join(@tmp, 'repo-trace.json')
    env = { 'GITHUB_SHA' => SHA, 'GITHUB_RUN_ID' => '4242' }
    output, status = Open3.capture2e(env, REPO_TRACE, '--results', results_dir, '--output', output_file,
                                     chdir: File.join(FIXTURES, 'repo'))
    assert status.success?, "bin/repo-trace exited #{status.exitstatus}:\n#{output}"
    assert File.exist?(output_file), 'bin/repo-trace wrote no trace file'
    JSON.parse(File.read(output_file))
  end

  def result_for(document, scenario)
    matches = document.fetch('results').select { |result| result['scenario'] == scenario }
    assert_equal 1, matches.size, "expected exactly one result for scenario #{scenario}, got #{matches.inspect}"
    matches.first
  end

  def line_of(path, pattern)
    File.readlines(path).index { |line| line.include?(pattern) } + 1
  end

  def write_trace(results)
    path = File.join(@tmp, 'trace.json')
    File.write(path, JSON.generate('schema' => 'greeterhq.repo-trace.v1', 'repo' => 'greeter-infra-modules', 'sha' => SHA,
                                   'run_id' => nil, 'recorded_at' => '2026-12-11T00:00:00Z', 'results' => results))
    path
  end

  def trace_result(requirement, scenario, status)
    { 'requirement' => requirement, 'scenario' => scenario, 'status' => status, 'source' => 'minitest',
      'location' => 'tests/scripts/fixture_test.rb:1' }
  end

  def trace_check(root, trace)
    assert File.executable?(TRACE_CHECK), 'bin/trace-check does not exist or is not executable'

    Open3.capture2e(TRACE_CHECK, '--root', root, '--trace', trace)
  end

  def test_trace_has_the_v1_shape
    document = repo_trace

    assert_equal %w[recorded_at repo results run_id schema sha], document.keys.sort
    assert_equal 'greeterhq.repo-trace.v1', document['schema']
    assert_equal 'greeter-infra-modules', document['repo']
    assert_equal SHA, document['sha']
    assert_equal '4242', document['run_id']
    assert_match(/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z/, document['recorded_at'])
    assert_equal 6, document['results'].size, 'expected 2 terraform, 2 conftest and 2 minitest results'
    document['results'].each do |result|
      assert_equal %w[location requirement scenario source status], result.keys.sort
    end
  end

  def test_results_map_test_names_to_slugs
    document = repo_trace
    tftest_line = line_of(File.join(FIXTURES, 'repo', TFTEST_FILE), 'run "invalid_account_id_is_rejected"')
    conftest_line = line_of(File.join(ROOT, CONFTEST_FILE), 'test_account_id_in_a_module_is_denied if')

    assert_equal({ 'requirement' => 'key-rotation-and-key-policy', 'scenario' => 'invalid-account-id-is-rejected',
                   'status' => 'passed', 'source' => 'terraform-test', 'location' => "#{TFTEST_FILE}:#{tftest_line}" },
                 result_for(document, 'invalid-account-id-is-rejected'))
    assert_equal({ 'requirement' => 'modules-contain-no-account-or-region-literals',
                   'scenario' => 'account-id-in-a-module-is-denied', 'status' => 'passed', 'source' => 'conftest',
                   'location' => "#{CONFTEST_FILE}:#{conftest_line}" },
                 result_for(document, 'account-id-in-a-module-is-denied'))
    assert_equal({ 'requirement' => 'quality-gates-run-in-a-fixed-order', 'scenario' => 'steps-run-in-the-documented-order',
                   'status' => 'passed', 'source' => 'minitest', 'location' => "#{MINITEST_FILE}:131" },
                 result_for(document, 'steps-run-in-the-documented-order'))
  end

  def test_failed_tests_are_recorded_as_failed
    document = repo_trace

    assert_equal 'failed', result_for(document, 'invalid-region-is-rejected')['status']
    assert_equal 'failed', result_for(document, 'region-name-in-a-module-is-denied')['status']
    assert_equal 'failed', result_for(document, 'a-failing-step-is-named-and-stops-the-run')['status']
  end

  def test_uncovered_scenarios_are_named
    trace = write_trace([trace_result('widgets-are-counted', 'counted-widget-passes', 'passed'),
                         trace_result('widgets-are-counted', 'failing-widget', 'failed')])
    output, status = trace_check(File.join(FIXTURES, 'specs-repo'), trace)

    refute status.success?, "bin/trace-check must fail when scenarios are uncovered:\n#{output}"
    %w[failing-widget missing-widget].each do |scenario|
      assert output.lines.any? { |line|
        line.include?('openspec/specs/widgets/spec.md') && line.include?('widgets-are-counted') && line.include?(scenario)
      }, "expected a line naming openspec/specs/widgets/spec.md, widgets-are-counted and #{scenario}:\n#{output}"
    end
    refute_includes output, 'counted-widget-passes'
  end

  def test_active_changes_count_and_archived_changes_do_not
    root = File.join(FIXTURES, 'changes-repo')

    output, status = trace_check(root, write_trace([]))
    refute status.success?, "a scenario in an active change with no result must fail:\n#{output}"
    assert_includes output, 'active-gadget-is-traced'
    refute_includes output, 'archived-relic-is-ignored'

    output, status = trace_check(root, write_trace([trace_result('gadgets-are-tracked', 'active-gadget-is-traced', 'passed')]))
    assert status.success?, "archived scenarios must not be required:\n#{output}"
  end

  def test_ci_uploads_the_trace_on_push_to_main
    assert File.exist?(CI), '.github/workflows/ci.yml does not exist'
    doc = YAML.safe_load_file(CI, aliases: false)
    job = (doc['jobs'] || {}).values.find { |candidate| candidate['name'] == 'Quality gates' }
    assert job, 'no job named "Quality gates" in ci.yml'

    upload = (job['steps'] || []).find { |step| step['uses'].to_s.start_with?('actions/upload-artifact@') }
    assert upload, 'the Quality gates job has no actions/upload-artifact step'
    assert_equal 'repo-trace', upload.dig('with', 'name')
    assert_equal 'tmp/repo-trace.json', upload.dig('with', 'path')
    condition = upload['if'].to_s.delete_prefix('${{').delete_suffix('}}').strip
    assert_equal "github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')", condition
  end
end
