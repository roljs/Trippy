# Spec Delta: Trip Management

## ADDED Requirements

### Requirement: Post-Trip automatic Photo Hub AppBar prominence
The system SHALL automatically surface a 1-tap Photo Hub icon in the active trip's top AppBar when the trip enters the `Post-Trip` stage (after `endDate`), while keeping Photo Hub accessible inside the top-right 3-dots menu during `Planning` and `In-Trip` stages so it never crowds the `In-Trip` Doc Wallet.

#### Scenario: Open a completed trip after its end date
- **WHEN** a user opens a trip whose `endDate` is in the past (`Post-Trip` stage) on mobile (< 600dp) or desktop
- **THEN** the top AppBar replaces the `In-Trip` Doc Wallet slot with the 1-tap Photo Hub button showing the count of linked albums without horizontal overflow
