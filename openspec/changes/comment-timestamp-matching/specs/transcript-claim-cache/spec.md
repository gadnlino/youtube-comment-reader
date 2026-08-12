## ADDED Requirements

### Requirement: Global English transcript cache per video
The system SHALL maintain at most one canonical English transcript cache record per video, shared across users, so a successful upload can be reused by subsequent clients without re-fetching captions from YouTube.

#### Scenario: Second user finds transcript ready
- **WHEN** a video already has a `ready` English transcript in the cache
- **THEN** a later client opening that video receives `ready` status and MUST NOT be required to fetch captions from YouTube

### Requirement: Atomic claim for single-flight fetch
When a video has no usable cached English transcript and is claimable, the system SHALL allow a client to obtain an exclusive claim lease via an atomic operation so that only one claimant worldwide is instructed to fetch and upload captions for that video at a time.

#### Scenario: First claimant wins
- **WHEN** two clients attempt to claim the same claimable video concurrently
- **THEN** exactly one receives a successful claim and the other receives pending (or equivalent) indicating another claimant holds the lease

#### Scenario: Claim includes duration-based TTL
- **WHEN** a client claims a video and supplies video duration
- **THEN** the server sets a claim expiry using a parameterized TTL derived from duration (with configured minimum and maximum bounds)

### Requirement: Release claim on failure
A claimant that cannot complete a successful transcript upload SHALL release the claim (explicit release preferred) so another client can claim. Claim TTL expiry SHALL also return the video to a claimable state if the claimant crashes without releasing.

#### Scenario: Explicit release after blocked fetch
- **WHEN** the claimant’s YouTube fetch fails (for example blocked or network error)
- **THEN** the client calls release and the server clears the lease so another client may claim after any applicable `retry_after`

#### Scenario: TTL expiry after crash
- **WHEN** a claimant becomes unreachable without releasing and the claim expiry elapses
- **THEN** the video becomes claimable again without waiting for an explicit release

### Requirement: Long cooldown when English captions are unavailable
When a claimant reports that no English captions exist (or equivalent permanent unavailability for English), the system SHALL release the claim and set a cooldown of at least two hours before another claim is allowed for that video.

#### Scenario: No English captions cooldown
- **WHEN** a claimant releases with `NO_CAPTIONS_EN` (or equivalent)
- **THEN** subsequent status responses indicate the video is not claimable until `retry_after` (at least two hours later)

#### Scenario: Transient failure allows earlier retry
- **WHEN** a claimant releases with a transient error code
- **THEN** the server applies a short or zero cooldown relative to the no-captions policy so another client can retry sooner than the no-captions cooldown

### Requirement: Upload only by current claimant
The system SHALL accept a transcript upload for a video only from the current valid claimant whose lease has not expired, then mark the transcript `ready` and persist segments for reuse.

#### Scenario: Successful upload becomes ready
- **WHEN** the valid claimant uploads a non-empty English segment list before claim expiry
- **THEN** the transcript status becomes `ready` and other clients can use the cached transcript without fetching

#### Scenario: Reject upload without claim
- **WHEN** a client without a valid claim attempts to upload a transcript
- **THEN** the server rejects the upload

### Requirement: Check cache on video open
When a user opens a video in the app, the client SHALL query transcript status before attempting a YouTube caption fetch, and SHALL only fetch when it has won a claim.

#### Scenario: Open video with ready cache
- **WHEN** the user opens a video whose English transcript is `ready`
- **THEN** the client skips YouTube caption fetch for that video

#### Scenario: Open video while pending
- **WHEN** the user opens a video whose transcript claim is held by another client
- **THEN** the client polls or waits without fetching from YouTube
