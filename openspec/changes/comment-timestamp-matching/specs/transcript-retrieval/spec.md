## ADDED Requirements

### Requirement: Client retrieves English timestamped captions
The Flutter client SHALL retrieve English transcript/captions for a public YouTube video by video ID without downloading video or audio media, and SHALL return ordered segments that each include text, start time in seconds, and duration in seconds.

#### Scenario: Successful English transcript fetch
- **WHEN** a public video with an available English caption track is fetched by the client
- **THEN** the client returns a non-empty ordered list of segments with `text`, `start`, and `duration`

#### Scenario: Prefer manual English over auto-generated
- **WHEN** both manual and auto-generated English caption tracks exist
- **THEN** the client prefers the manually provided English track and records whether the chosen track is generated

#### Scenario: No English captions
- **WHEN** a video has no English caption track (manual or auto-generated)
- **THEN** the client fails with a typed `NO_CAPTIONS_EN` (or equivalent) error rather than returning an empty silent success

### Requirement: Do not scrape captions from bare AWS matcher egress
Production caption retrieval for end users SHALL occur on the client (device network identity). The matcher service SHALL NOT depend on scraping YouTube timedtext from bare AWS Lambda egress as its primary transcript source.

#### Scenario: Matcher uses cached or uploaded segments
- **WHEN** the matcher runs for a video
- **THEN** it uses server-cached transcript/chunk data previously uploaded through the claim/cache flow (or evaluation fixtures), not a live YouTube scrape from the matcher Lambda

### Requirement: Surface distinguishable fetch failures
The client caption fetch module SHALL map failures to distinguishable error codes suitable for claim release (including at least blocked/unavailable, timeout/network, parse failure, and no English captions).

#### Scenario: Blocked or failed fetch
- **WHEN** YouTube blocks the request or the fetch otherwise fails before a valid segment list is obtained
- **THEN** the client surfaces a typed error that the claim orchestration can use to release the claim

### Requirement: Canonical segment schema for all sources
All transcript sources (client upload, fixtures, optional dev tools) SHALL normalize to the same segment schema so chunking and matching remain source-agnostic.

#### Scenario: Fixture and live uploads interoperate
- **WHEN** evaluation fixtures and a client-uploaded transcript both supply segments for matching
- **THEN** both are accepted as ordered `{ text, start, duration }` lists with optional language / `is_generated` metadata
