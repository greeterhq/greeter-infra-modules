# frozen_string_literal: true

# The fixture repo's only script test. It logs that the script-test step ran
# and then passes.

require 'json'
require 'minitest/autorun'

File.open(ENV.fetch('FAKEBIN_LOG'), 'a') do |log|
  log.puts(JSON.generate('dir' => '.', 'tool' => 'script-tests', 'args' => []))
end

class FixturePassesTest < Minitest::Test
  def test_passes
    assert true
  end
end
