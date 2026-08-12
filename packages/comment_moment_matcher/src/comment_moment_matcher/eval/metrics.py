from __future__ import annotations

from dataclasses import dataclass
from typing import Optional, Sequence


@dataclass
class EvalExample:
    comment: str
    video_id: str
    label_type: str  # semantic | explicit | no_match | visual
    expected_start_sec: Optional[float] = None


@dataclass
class Prediction:
    method: str
    predicted_start_sec: Optional[float]
    candidate_starts: Sequence[float]


@dataclass
class MetricSummary:
    total: int
    within_10: float
    within_30: float
    within_60: float
    top3_within_30: float
    no_match_precision: float
    no_match_recall: float


def _is_hit(predicted: Optional[float], expected: Optional[float], tol: float) -> bool:
    if predicted is None or expected is None:
        return False
    return abs(predicted - expected) <= tol


def compute_metrics(
    examples: Sequence[EvalExample],
    predictions: Sequence[Prediction],
) -> MetricSummary:
    if len(examples) != len(predictions):
        raise ValueError("examples and predictions length mismatch")

    timed = [
        (ex, pred)
        for ex, pred in zip(examples, predictions)
        if ex.label_type in ("semantic", "explicit") and ex.expected_start_sec is not None
    ]
    no_match_labels = [
        (ex, pred)
        for ex, pred in zip(examples, predictions)
        if ex.label_type in ("no_match", "visual")
    ]

    def rate(tol: float) -> float:
        if not timed:
            return 0.0
        hits = sum(
            1 for ex, pred in timed if _is_hit(pred.predicted_start_sec, ex.expected_start_sec, tol)
        )
        return hits / len(timed)

    top3 = 0
    for ex, pred in timed:
        if any(abs(s - (ex.expected_start_sec or 0)) <= 30 for s in pred.candidate_starts[:3]):
            top3 += 1
    top3_rate = (top3 / len(timed)) if timed else 0.0

    # no-match: predicted abstention
    predicted_abstain = [pred.method == "no_reliable_match" for _, pred in no_match_labels]
    all_abstain = [pred.method == "no_reliable_match" for _, pred in zip(examples, predictions)]
    true_no_match = [ex.label_type in ("no_match", "visual") for ex in examples]

    tp = sum(1 for a, t in zip(all_abstain, true_no_match) if a and t)
    fp = sum(1 for a, t in zip(all_abstain, true_no_match) if a and not t)
    fn = sum(1 for a, t in zip(all_abstain, true_no_match) if not a and t)
    precision = tp / (tp + fp) if (tp + fp) else 0.0
    recall = tp / (tp + fn) if (tp + fn) else 0.0

    return MetricSummary(
        total=len(examples),
        within_10=rate(10),
        within_30=rate(30),
        within_60=rate(60),
        top3_within_30=top3_rate,
        no_match_precision=precision,
        no_match_recall=recall,
    )
