## ADDED Requirements

### Requirement: Build overlapping semantic chunks
The system SHALL transform ordered caption segments into overlapping time windows, each containing a start time, end time, and concatenated text of overlapping caption snippets.

#### Scenario: Default overlapping windows
- **WHEN** a transcript is chunked with duration 40 seconds and overlap 20 seconds
- **THEN** successive chunks cover ranges such as `[0,40)`, `[20,60)`, `[40,80)`, … and each chunk text aggregates captions intersecting that range

#### Scenario: Configurable chunk parameters
- **WHEN** the caller provides different chunk duration and overlap values
- **THEN** the chunker produces windows using those parameters without code changes to matching logic

### Requirement: Skip unusable chunks
The system SHALL omit chunks whose aggregated text is empty or below a configurable minimum length so sparse or silent windows do not pollute retrieval.

#### Scenario: Near-empty window filtered
- **WHEN** a time window contains only whitespace or below-minimum text after aggregation
- **THEN** that window is excluded from the chunk list used for embedding

### Requirement: Chunk when transcript becomes ready
When an English transcript is successfully stored as `ready`, the system SHALL produce chunks (and subsequent embeddings) from that canonical segment list for use by the matcher.

#### Scenario: Ready transcript triggers chunk pipeline
- **WHEN** a valid claimant upload marks a video transcript `ready`
- **THEN** the system builds overlapping chunks from the stored English segments for that video
