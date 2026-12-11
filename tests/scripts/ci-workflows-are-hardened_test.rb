# frozen_string_literal: true

# Requirement: CI workflows are hardened (module-quality-gates).
# The two bin/check-action-pins scenarios are here; the three policy scenarios
# are rego tests in policy/tests/ci-workflows-are-hardened_test.rego.
# bin/check-action-pins already exists, so these tests describe its current
# behaviour and are expected to pass before any other work in this change.

require 'test_helper'
require 'open3'

class CiWorkflowsAreHardenedTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  CHECK_ACTION_PINS = File.join(ROOT, 'bin', 'check-action-pins')

  def run_pins(fixture)
    Open3.capture2e(CHECK_ACTION_PINS, File.join('tests', 'fixtures', 'workflows', fixture), chdir: ROOT)
  end

  def test_unpinned_action_is_rejected
    { 'unpinned-tag.yml' => 'referenced by tag or branch, expected a 40-character commit SHA',
      'major-tag-comment.yml' => 'SHA has no exact vX.Y.Z tag comment' }.each do |fixture, reason|
      output, status = run_pins(fixture)

      assert_equal 1, status.exitstatus, "#{fixture} must be rejected"
      assert_includes output, "tests/fixtures/workflows/#{fixture}:9:", "#{fixture}: the output must name the file and line"
      assert_includes output, reason, "#{fixture}: the output must give the reason"
    end
  end

  def test_pinned_action_is_accepted
    output, status = run_pins('pinned.yml')

    assert_equal 0, status.exitstatus, "a SHA with an exact tag comment must be accepted:\n#{output}"
    assert_empty output
  end
end
