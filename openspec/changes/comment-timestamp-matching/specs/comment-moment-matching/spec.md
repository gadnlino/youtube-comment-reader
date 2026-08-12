## ADDED Requirements

### Requirement: Prefer explicit timestamps in comments
The system SHALL detect explicit timestamp references in comment text (such as `2:35`, `12:04`, `1:02:35`, `at 4:20`, or phrases like `around 10 minutes`) and, when present, SHALL treat that time as the primary match method instead of semantic retrieval.

#### Scenario: Clock-style timestamp
- **WHEN** a comment contains `4:32 this was hilarious`
- **THEN** the result uses method `explicit_timestamp` with start time 272 seconds (and a human-readable timestamp string)

#### Scenario: Relative minute phrase
- **WHEN** a comment contains a resolvable relative time phrase such as `around 10 minutes`
- **THEN** the system maps it to an approximate start time and marks the method as explicit rather than semantic

### Requirement: Semantic match via embeddings against cached chunks
When no usable explicit timestamp is found, the system SHALL embed the comment through a pluggable embedding provider, compare it with cached transcript chunk embeddings for the video’s English transcript, compute cosine similarity, and return the top N most similar chunks as candidates.

#### Scenario: Top-N candidates returned
- **WHEN** a comment without an explicit timestamp is matched against a video with ready chunk embeddings
- **THEN** the result includes up to N candidates each with start, end, and embedding similarity, ordered by similarity descending

#### Scenario: Transcript embeddings computed once per video
- **WHEN** an English transcript first becomes `ready` (or when embeddings for the configured model are missing)
- **THEN** transcript chunk embeddings are generated once and reused for subsequent comment matches on that video and model

### Requirement: Separate similarity from confidence
The system SHALL NOT treat raw embedding similarity alone as match certainty. Results SHALL expose embedding similarity separately from a final confidence estimate that considers relative candidate strength (for example, margin between top candidates).

#### Scenario: Strong margin
- **WHEN** the top candidate similarity substantially exceeds the second candidate
- **THEN** final confidence is higher than when top candidates are nearly tied at similar scores

#### Scenario: Ambiguous near-ties
- **WHEN** the top few candidates have nearly equal similarity
- **THEN** the system reflects ambiguity in confidence and may return `no_reliable_match` according to policy rather than forcing a single winner

### Requirement: Allow no reliable match
The system SHALL be able to return a null match with method `no_reliable_match` (and a low confidence estimate) instead of inventing a timestamp for vague, visual-only, or otherwise unresolvable comments.

#### Scenario: Vague comment
- **WHEN** a comment such as `Exactly!` or `This part was hilarious` yields weak or ambiguous candidates
- **THEN** the system returns `match: null` with method `no_reliable_match`

#### Scenario: Visual-only reference
- **WHEN** a comment refers primarily to on-screen visual content not evidenced in the transcript
- **THEN** the system treats the case as potentially unresolvable and does not require a forced semantic match

### Requirement: Structured match output
The system SHALL produce a structured result per comment including comment identity/text when available, selected match (or null), candidate list, method discriminator, and confidence-related fields.

#### Scenario: Semantic match payload
- **WHEN** semantic matching selects a best chunk
- **THEN** the payload includes match start/end, formatted timestamp, transcript excerpt, confidence, candidates with similarities, and method `semantic_match`

### Requirement: Extensible comment context model
The comment data model SHALL allow optional parent or thread context fields so reply-aware matching can be added later without breaking the result schema.

#### Scenario: Reply fields present but unused
- **WHEN** a comment record includes optional parent text or thread context in the data model
- **THEN** the v1 matcher may ignore those fields while still accepting and serializing them

### Requirement: Matcher runs without live YouTube access
The comment-moment matcher service SHALL perform matching using cached transcript/embedding data and SHALL NOT require live YouTube caption access during match requests.

#### Scenario: Match with ready cache only
- **WHEN** a match is requested for a video whose English transcript and chunk embeddings are ready
- **THEN** the matcher returns structured results without calling YouTube
