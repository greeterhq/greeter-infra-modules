# frozen_string_literal: true

# Requirement: The dispatch key is scoped to the Notify docs job (module-quality-gates).
# The policy scenarios are rego tests in
# policy/tests/the-dispatch-key-is-scoped-to-the-notify-docs-job_test.rego; the
# yaml scenario is here. It runs the real bin/check in a copy of
# tests/fixtures/check-repo, with the stub tools in tests/fixtures/fakebin first
# on PATH, and reads the logged calls.

require 'test_helper'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'

class TheDispatchKeyIsScopedToTheNotifyDocsJobTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  BIN_CHECK = File.join(ROOT, 'bin', 'check')
  FIXTURE_REPO = File.join(ROOT, 'tests', 'fixtures', 'check-repo')
  FAKEBIN = File.join(ROOT, 'tests', 'fixtures', 'fakebin')

  def setup
    @tmp = Dir.mktmpdir('yaml-workflows')
    @repo = File.join(@tmp, 'repo')
    @fakebin = File.join(@tmp, 'fakebin')
    FileUtils.cp_r(FIXTURE_REPO, @repo)
    FileUtils.cp_r(FAKEBIN, @fakebin)
    (Dir.glob(File.join(@fakebin, '*')) + Dir.glob(File.join(@repo, 'bin', '*'))).each { |file| FileUtils.chmod(0o755, file) }
    @log = File.join(@tmp, 'calls.jsonl')
    FileUtils.touch(@log)
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  def run_check
    env = { 'PATH' => "#{@fakebin}#{File::PATH_SEPARATOR}#{ENV.fetch('PATH')}", 'FAKEBIN_LOG' => @log,
            'FAKEBIN_ROOT' => File.realpath(@repo), 'FAKEBIN_DIR' => @fakebin, 'FAKEBIN_FAIL' => nil }
    output, status = Open3.capture2e(env, BIN_CHECK, chdir: @repo)
    [output, status, File.readlines(@log, chomp: true).map { |line| JSON.parse(line) }]
  end

  def test_yaml_workflows_are_checked
    assert File.executable?(BIN_CHECK), 'bin/check does not exist or is not executable'
    yaml_workflow = '.github/workflows/extra.yaml'
    FileUtils.cp(File.join(@repo, '.github', 'workflows', 'ci.yml'), File.join(@repo, yaml_workflow))

    output, status, entries = run_check
    assert status.success?, "bin/check exited #{status.exitstatus}:\n#{output}"

    policy_call = entries.find { |entry| entry['tool'] == 'conftest' && entry['args'].include?('workflow') && entry['args'].include?('--combine') }
    assert policy_call, "bin/check made no conftest workflow call: #{entries.inspect}"
    assert_includes policy_call['args'], '.github/workflows/ci.yml'
    assert_includes policy_call['args'], yaml_workflow, 'the workflow policy must be given the .yaml workflow'

    pins_call = entries.find { |entry| entry['tool'] == 'bin/check-action-pins' }
    assert pins_call, "bin/check made no bin/check-action-pins call: #{entries.inspect}"
    assert_includes pins_call['args'], '.github/workflows/ci.yml'
    assert_includes pins_call['args'], yaml_workflow, 'bin/check-action-pins must be given the .yaml workflow'
  end
end
