# frozen_string_literal: true

# Requirement: Quality gates run in a fixed order (module-quality-gates).
# One test per scenario, named test_<scenario_slug_with_underscores>.
#
# The bin/check tests run the real bin/check inside a copy of
# tests/fixtures/check-repo, with the stub tools in tests/fixtures/fakebin first
# on PATH. Every stub appends {dir, tool, args} to a log, and the tests read the
# order of calls from it (design D3).

require 'test_helper'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
require 'yaml'

class QualityGatesRunInAFixedOrderTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  BIN_CHECK = File.join(ROOT, 'bin', 'check')
  CI = File.join(ROOT, '.github', 'workflows', 'ci.yml')
  FIXTURE_REPO = File.join(ROOT, 'tests', 'fixtures', 'check-repo')
  FAKEBIN = File.join(ROOT, 'tests', 'fixtures', 'fakebin')

  # One expected call: where it runs, which tool, and args it must include.
  Call = Struct.new(:at, :tool, :args) do
    def matches?(entry)
      entry['tool'] == tool && args.all? { |arg| entry['args'].include?(arg) } && located?(entry)
    end

    def to_s
      "#{tool} #{args.join(' ')} (#{at})"
    end

    private

    def located?(entry)
      return entry['dir'] == '.' && entry['args'].none? { |arg| arg.start_with?('-chdir=') } if at == '.'

      entry['dir'] == at || entry['args'].include?(at) || entry['args'].include?("-chdir=#{at}")
    end
  end

  def call(at, tool, *args)
    Call.new(at, tool, args)
  end

  def terraform_module_calls(dir)
    [call(dir, 'terraform', 'init', '-backend=false'), call(dir, 'terraform', 'validate'), call(dir, 'terraform', 'test')]
  end

  # Phases run in order; calls inside a phase may run in any order, except
  # that each chain inside a phase keeps its own order.
  def expected_phases
    [
      { calls: [call('.', 'terraform', 'fmt', '-check', '-recursive')] },
      { calls: terraform_module_calls('modules/a') + terraform_module_calls('modules/b'),
        chains: [terraform_module_calls('modules/a'), terraform_module_calls('modules/b')] },
      { calls: [call('.', 'tflint', '--init')] },
      { calls: [call('.', 'tflint', '--recursive')] },
      { calls: [call('.', 'checkov', 'modules')] },
      { calls: [call('.', 'conftest', 'verify')] },
      { calls: example_plan_calls, chains: [example_plan_calls] },
      { calls: [call('.', 'conftest', 'test', 'plan_iam', 'plan_dynamodb')] },
      { calls: [call('.', 'conftest', 'test', 'hcl_literals'), call('.', 'conftest', 'test', 'examples_provider'),
                call('.', 'conftest', 'test', 'workflow'), call('.', 'conftest', 'test', 'dependabot')] },
      { calls: [call('modules/a', 'terraform-docs', '--output-check'), call('modules/b', 'terraform-docs', '--output-check')] },
      { calls: [call('.', 'bin/check-action-pins', '.github/workflows/ci.yml')] },
      { calls: [call('.', 'script-tests')] },
      { calls: [call('.', 'bin/repo-trace')] },
      { calls: [call('.', 'bin/trace-check')] }
    ]
  end

  def example_plan_calls
    [call('examples/x', 'terraform', 'init', '-backend=false'), call('examples/x', 'terraform', 'plan'),
     call('examples/x', 'terraform', 'show', '-json')]
  end

  def setup
    @tmp = Dir.mktmpdir('check-repo')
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

  def run_check(fail: nil)
    assert File.executable?(BIN_CHECK), 'bin/check does not exist or is not executable'

    env = { 'PATH' => "#{@fakebin}#{File::PATH_SEPARATOR}#{ENV.fetch('PATH')}", 'FAKEBIN_LOG' => @log,
            'FAKEBIN_ROOT' => File.realpath(@repo), 'FAKEBIN_DIR' => @fakebin, 'FAKEBIN_FAIL' => fail&.to_json }
    output, status = Open3.capture2e(env, BIN_CHECK, chdir: @repo)
    [output, status, File.readlines(@log, chomp: true).map { |line| JSON.parse(line) }]
  end

  def index_of(entries, expected, after)
    entries.each_index.find { |index| index > after && expected.matches?(entries[index]) }
  end

  def assert_phases_in_order(entries)
    after = -1
    expected_phases.each do |phase|
      indexes = phase[:calls].to_h { |expected| [expected, index_of(entries, expected, after)] }
      missing = indexes.select { |_, index| index.nil? }.keys
      assert_empty missing.map(&:to_s), "calls missing or out of order after log index #{after}: #{entries.inspect}"
      Array(phase[:chains]).each do |chain|
        chain_indexes = chain.map { |expected| indexes.fetch(expected) }
        assert_equal chain_indexes.sort, chain_indexes, "calls out of order: #{chain.map(&:to_s).join(' -> ')}"
      end
      after = indexes.values.max
    end
  end

  def workflow
    assert File.exist?(CI), '.github/workflows/ci.yml does not exist'
    YAML.safe_load_file(CI, aliases: false)
  end

  def job_named(doc, name)
    job = (doc['jobs'] || {}).values.find { |candidate| candidate['name'] == name }
    assert job, "no job named #{name.inspect} in ci.yml"
    job
  end

  def run_lines(job)
    (job['steps'] || []).flat_map { |step| step['run'].to_s.lines.map(&:strip) }
  end

  def test_steps_run_in_the_documented_order
    output, status, entries = run_check

    assert status.success?, "bin/check exited #{status.exitstatus}:\n#{output}"
    assert_phases_in_order(entries)
  end

  def test_a_failing_step_is_named_and_stops_the_run
    output, status, entries = run_check(fail: { tool: 'tflint', args: ['--recursive'] })

    refute status.success?, 'bin/check must exit non-zero when a step fails'
    assert_match(/FAILED.*tflint --recursive/, output, 'the failure message must name the failing step')
    last = entries.last
    assert last && last['tool'] == 'tflint' && last['args'].include?('--recursive'),
           "no step may run after the failing one; last call was #{last.inspect}"
  end

  def test_terraform_steps_cover_every_module
    output, status, entries = run_check(fail: { tool: 'terraform', args: ['test'], at: 'modules/b' })

    refute status.success?, 'bin/check must exit non-zero when terraform test fails in a module'
    assert_match(%r{FAILED.*modules/b}, output, 'the failure message must name the module directory')
    %w[modules/a modules/b].each do |dir|
      terraform_module_calls(dir).each do |expected|
        assert entries.any? { |entry| expected.matches?(entry) }, "expected #{expected} in #{entries.inspect}"
      end
    end
    refute entries.any? { |entry| entry['tool'] == 'tflint' }, 'no step may run after the failing module'
  end

  def test_ci_runs_the_quality_gates_job
    doc = workflow
    triggers = doc['on'] || doc[true]

    assert triggers.is_a?(Hash), 'ci.yml must list its triggers under on:'
    assert triggers.key?('pull_request'), 'ci.yml must run on pull_request'
    assert_equal ['main'], triggers.dig('push', 'branches'), 'ci.yml must run on push to main only'
    assert_includes run_lines(job_named(doc, 'Quality gates')), 'bin/check', 'the Quality gates job must run bin/check'
  end

  def test_ci_validates_openspec
    lines = run_lines(job_named(workflow, 'OpenSpec'))

    assert lines.any? { |line| line.include?('@fission-ai/openspec@1.14.1') },
           "the OpenSpec job must install @fission-ai/openspec@1.14.1, got #{lines.inspect}"
    assert lines.any? { |line| line.match?(/openspec(@1\.14\.1)? validate --all --strict\z/) },
           "the OpenSpec job must run openspec validate --all --strict, got #{lines.inspect}"
  end
end
