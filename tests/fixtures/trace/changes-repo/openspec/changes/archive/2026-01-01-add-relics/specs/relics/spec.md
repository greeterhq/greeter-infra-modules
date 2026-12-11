# Spec Delta

## Purpose

Fixture delta in an archived change for the bin/trace-check tests. Not a real capability.

## ADDED Requirements

### Requirement: Relics are kept
The fixture SHALL keep relics.

#### Scenario: Archived relic is ignored
- **WHEN** a scenario exists only in an archived change
- **THEN** bin/trace-check does not require a result for it
