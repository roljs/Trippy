# Spec Delta: MCP Server Integration

## ADDED Requirements

### Requirement: Real-time PAT usage tracking for live connection verification
The system SHALL record a `lastUsedAt` timestamp on `/mcp_api_keys/{keyHash}` whenever the Trippy MCP Server authenticates a request with a Personal Access Token so client onboarding wizards can verify live assistant connectivity in real time.

#### Scenario: First authenticated MCP call verifies a newly generated PAT
- **WHEN** a user's AI assistant invokes an MCP tool (such as `trippy_list_trips`) using a newly generated PAT from the Setup Wizard
- **THEN** the MCP server updates `lastUsedAt` on that token's `/mcp_api_keys/{keyHash}` document without adding perceptible request latency, enabling the Trippy client to confirm connectivity immediately
