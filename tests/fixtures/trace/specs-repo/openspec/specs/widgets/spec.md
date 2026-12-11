# widgets Specification

## Purpose
Fixture spec for the bin/trace-check tests in tests/scripts. Not a real capability.

## Requirements

### Requirement: Widgets are counted
The fixture SHALL count widgets.

#### Scenario: Counted widget passes
- **WHEN** a widget is counted
- **THEN** the trace has a passed result for this scenario

#### Scenario: Failing widget
- **WHEN** a widget is counted wrongly
- **THEN** the trace has only a failed result for this scenario

#### Scenario: Missing widget
- **WHEN** a widget is never counted
- **THEN** the trace has no result for this scenario
