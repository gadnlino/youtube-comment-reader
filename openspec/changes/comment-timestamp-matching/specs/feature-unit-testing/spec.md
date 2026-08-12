## ADDED Requirements

### Requirement: Unit tests required for each feature area
Every feature area delivered by this change (transcript retrieval/error mapping, transcript claim/cache, transcript chunking, comment-moment matching, and match-evaluation metrics) SHALL have explicit unit tests. Work on an area is not complete until those unit tests pass.

#### Scenario: Feature complete only when tests pass
- **WHEN** an implementer finishes code for a feature area listed in this change
- **THEN** the corresponding unit test suite MUST pass before the area is marked done

### Requirement: Claim and cache behavior covered by unit tests
Unit tests SHALL cover atomic claim success/conflict, release clearing the lease, duration-based TTL expiry returning the video to claimable, rejection of upload without a valid claim, and `NO_CAPTIONS_EN` cooldown of at least two hours.

#### Scenario: No-captions cooldown asserted in tests
- **WHEN** unit tests simulate a release with `NO_CAPTIONS_EN`
- **THEN** they assert the video is not claimable until `retry_after` at least two hours later

### Requirement: Matcher core covered by unit tests
Unit tests SHALL cover chunk boundary/overlap/min-length behavior, explicit timestamp parsing, cosine top-N ordering, confidence margin behavior, and `no_reliable_match` outcomes using fixtures (no live YouTube required).

#### Scenario: Chunker and matcher tests use fixtures
- **WHEN** matcher/chunker unit tests run
- **THEN** they use synthetic or fixture segments and pass without calling YouTube

### Requirement: Client orchestration covered by unit tests
Unit tests SHALL cover Flutter (or client-module) branches for ready/pending/claimable/cooldown, successful upload after claim, and release on fetch failure, using mocked status/claim/fetch dependencies.

#### Scenario: Release on fetch failure
- **WHEN** unit tests simulate a won claim followed by a typed fetch failure
- **THEN** they assert a release call occurs and no successful upload is attempted
