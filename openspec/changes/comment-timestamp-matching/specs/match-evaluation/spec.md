## ADDED Requirements

### Requirement: Labeled evaluation dataset format
The evaluation tooling SHALL accept a JSON dataset of examples that each include at least a comment string, a video identity, and either an expected timestamp in seconds or an explicit no-match / visual label type.

#### Scenario: Load evaluation examples
- **WHEN** an evaluation run is started with a valid dataset file
- **THEN** the system loads all examples and reports the count of semantic, explicit, and no-match labels

### Requirement: Support fixture transcripts independent of live fetch
Evaluation SHALL be able to run against fixture or pre-cached English transcripts so matcher quality can be measured without depending on live YouTube claim/fetch success.

#### Scenario: Eval with fixture segments
- **WHEN** an evaluation example references fixture transcript segments for a video
- **THEN** metrics are computed using those segments even if live caption fetch is unavailable

### Requirement: Report tolerance and ranking metrics
The evaluation tooling SHALL measure matching quality using time-tolerance hits and ranking metrics, including match within ±10, ±30, and ±60 seconds of the expected start, and whether any of the top-3 candidates falls within ±30 seconds.

#### Scenario: Semantic hit within tolerance
- **WHEN** a predicted match start is 18 seconds away from the labeled expected start
- **THEN** the example counts as a hit for ±30 and ±60 metrics but not for ±10

#### Scenario: Top-3 candidate accuracy
- **WHEN** the best match is wrong but a top-3 candidate is within ±30 seconds of the label
- **THEN** the top-3 accuracy metric counts the example as correct while the primary ±30 hit metric does not

### Requirement: Evaluate no-match detection
For examples labeled as no-match or visual/unresolvable, the evaluation tooling SHALL measure whether the system returned `no_reliable_match` instead of a forced timestamp.

#### Scenario: Correct abstention
- **WHEN** a vague or visual-only labeled example is evaluated
- **THEN** returning method `no_reliable_match` counts as a correct no-match detection

### Requirement: Support ablation comparisons
The evaluation tooling SHALL allow comparing runs that vary chunk duration/overlap, embedding model identity, and (when enabled) embedding-only versus embedding-plus-rerank configurations, emitting a concise metric summary per configuration.

#### Scenario: Compare two chunk sizes
- **WHEN** the same dataset is evaluated with two chunk duration settings
- **THEN** the tooling produces side-by-side metric summaries for each configuration
