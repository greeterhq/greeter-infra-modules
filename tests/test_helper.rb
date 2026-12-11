# frozen_string_literal: true

# Shared setup for the script tests in tests/scripts.
#
# Besides loading minitest, it registers a reporter that records every test
# result for bin/repo-trace (design D6). One JSON list is written when the run
# ends, to ENV['MINITEST_RESULTS'] or tmp/results/minitest.json:
#
#   [{"file": "tests/scripts/<requirement-slug>_test.rb", "line": 12,
#     "name": "test_<scenario_slug>", "status": "passed"}, ...]
#
# status is passed, failed (failures and errors) or skipped. Only the file,
# line, method name and status are recorded, never messages or output.
# Works with minitest 5 (Ruby 3.3) and minitest 6 (Ruby 4.0). Stdlib and
# bundled gems only.

require 'fileutils'
require 'json'
require 'minitest/autorun'

module RepoTraceResults
  ROOT = File.expand_path('..', __dir__)
  DEFAULT_PATH = File.join(ROOT, 'tmp', 'results', 'minitest.json')

  # Records one entry per test and writes them all in #report.
  class Reporter < Minitest::AbstractReporter
    def initialize(path)
      super()
      @path = path
      @results = []
    end

    def record(result)
      file, line = result.source_location
      @results << { 'file' => relative(file), 'line' => line, 'name' => result.name, 'status' => status_of(result) }
    end

    def report
      FileUtils.mkdir_p(File.dirname(@path))
      File.write(@path, "#{JSON.pretty_generate(@results)}\n")
    end

    private

    def status_of(result)
      return 'skipped' if result.skipped?

      result.passed? ? 'passed' : 'failed'
    end

    def relative(file)
      File.expand_path(file).delete_prefix("#{ROOT}/")
    end
  end

  def self.path
    File.expand_path(ENV.fetch('MINITEST_RESULTS', DEFAULT_PATH), ROOT)
  end
end

module Minitest
  def self.plugin_repo_trace_results_init(_options)
    reporter << RepoTraceResults::Reporter.new(RepoTraceResults.path)
  end
end

Minitest.extensions << 'repo_trace_results' unless Minitest.extensions.include?('repo_trace_results')
