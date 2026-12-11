# frozen_string_literal: true

# Shared body of the stub tools used by
# tests/scripts/quality-gates-run-in-a-fixed-order_test.rb.
#
# Each call appends one JSON line to ENV['FAKEBIN_LOG']:
#   {"dir": "<cwd relative to FAKEBIN_ROOT, or .>", "tool": "<name>", "args": [...]}
#
# It exits 1 when ENV['FAKEBIN_FAIL'] (JSON {"tool", "args", "at"}) matches the
# call: same tool, every listed arg present, and, when "at" is given, the call
# runs in that directory or names it as an argument or -chdir=. Otherwise 0.
# Stdlib only.

require 'json'

tool = defined?(FAKE_TOOL_NAME) ? FAKE_TOOL_NAME : File.basename($PROGRAM_NAME)
root = File.realpath(ENV.fetch('FAKEBIN_ROOT', Dir.pwd))
cwd = File.realpath(Dir.pwd)
dir = cwd == root ? '.' : cwd.delete_prefix("#{root}/")

File.open(ENV.fetch('FAKEBIN_LOG'), 'a') do |log|
  log.puts(JSON.generate('dir' => dir, 'tool' => tool, 'args' => ARGV))
end

failure = ENV['FAKEBIN_FAIL'] && JSON.parse(ENV['FAKEBIN_FAIL'])
exit 0 unless failure && failure['tool'] == tool
exit 0 unless Array(failure['args']).all? { |arg| ARGV.include?(arg) }

at = failure['at']
exit 1 if at.nil? || dir == at || ARGV.include?(at) || ARGV.include?("-chdir=#{at}")

exit 0
