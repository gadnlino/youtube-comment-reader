Ablation notes (fixture dataset + FakeEmbeddingProvider)

Command:
  python -m comment_moment_matcher.cli --dataset data/eval/sample_dataset.json --ablate

Observation:
  Fixture lexical overlap is strong for the "production database" comment under both
  40/20 and 60/30 chunking with the fake embedder. Explicit timestamp cases are
  independent of chunk size. No-match / visual labels exercise abstention policy.

  Real sentence-transformer quality should be measured separately once EN transcripts
  are available via the claim/cache path; do not treat FakeEmbeddingProvider scores
  as production accuracy.
