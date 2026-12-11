# Spec Delta

## Purpose

Fixture delta for the bin/trace-check tests in tests/scripts. Not a real capability.

## ADDED Requirements

### Requirement: Gadgets are tracked
The fixture SHALL track gadgets.

#### Scenario: Active gadget is traced
- **WHEN** a gadget is tracked in an active change
- **THEN** bin/trace-check requires a passed result for it
