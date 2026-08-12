from comment_moment_matcher.eval.metrics import EvalExample, Prediction, compute_metrics


def test_tolerance_and_top3_and_no_match():
    examples = [
        EvalExample("a", "v", "semantic", expected_start_sec=100),
        EvalExample("b", "v", "semantic", expected_start_sec=200),
        EvalExample("c", "v", "no_match"),
        EvalExample("d", "v", "visual"),
    ]
    predictions = [
        Prediction("semantic_match", 118, [118, 500, 900]),  # within 30, not 10
        Prediction("semantic_match", 900, [210, 900, 50]),  # top3 hit within 30
        Prediction("no_reliable_match", None, []),
        Prediction("semantic_match", 10, [10]),  # false positive match for visual
    ]
    summary = compute_metrics(examples, predictions)
    assert summary.within_10 == 0.0
    assert summary.within_30 == 0.5
    assert summary.within_60 == 0.5
    assert summary.top3_within_30 == 1.0
    assert summary.no_match_recall == 0.5
    assert summary.no_match_precision == 1.0
