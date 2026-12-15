# frozen_string_literal: true

# Requirement: CI runs weekly (module-quality-gates).
# One test per scenario, named test_<scenario_slug_with_underscores>.

require 'test_helper'
require 'yaml'

class CiRunsWeeklyTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  CI = File.join(ROOT, '.github', 'workflows', 'ci.yml')

  def triggers
    assert File.exist?(CI), '.github/workflows/ci.yml does not exist'
    doc = YAML.safe_load_file(CI, aliases: false)
    on = doc['on'] || doc[true]
    assert on.is_a?(Hash), 'ci.yml must list its triggers under on:'
    on
  end

  def test_weekly_schedule_trigger
    schedule = triggers['schedule']
    assert schedule.is_a?(Array), 'ci.yml must have a schedule trigger'
    assert_equal 1, schedule.size, 'the schedule must have exactly one entry'

    fields = schedule.first['cron'].to_s.split
    assert_equal 5, fields.size, "cron must have five fields, got #{schedule.first['cron'].inspect}"
    minute, hour, day_of_month, month, day_of_week = fields
    refute_equal '17', minute, "the minute must differ from greeter-http's 17"
    assert_match(/\A\d+\z/, hour)
    assert_equal '*', day_of_month
    assert_equal '*', month
    assert_match(/\A\d\z/, day_of_week)
  end

  def test_existing_triggers_are_kept
    on = triggers

    assert on.key?('pull_request'), 'ci.yml must run on pull_request'
    assert_equal ['main'], on.dig('push', 'branches')
  end
end
