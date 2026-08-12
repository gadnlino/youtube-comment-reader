from __future__ import annotations

import argparse
import json
from pathlib import Path

from comment_moment_matcher.eval.metrics import EvalExample, Prediction, compute_metrics
from comment_moment_matcher.matching.embeddings import FakeEmbeddingProvider
from comment_moment_matcher.matching.matcher import match_comment
from comment_moment_matcher.models.types import TranscriptSegment


def _load_dataset(path: Path) -> tuple[list[EvalExample], dict[str, list[TranscriptSegment]]]:
    raw = json.loads(path.read_text(encoding="utf-8"))
    examples: list[EvalExample] = []
    transcripts: dict[str, list[TranscriptSegment]] = {}

    shared = {}
    items = raw
    if isinstance(raw, dict):
        shared = raw.get("shared_transcripts") or {}
        items = raw.get("examples") or []
    elif isinstance(raw, list) and raw and "shared_transcripts" in raw[0]:
        shared = raw[0].get("shared_transcripts") or {}
        items = raw[1:]

    for vid, segs in shared.items():
        transcripts[vid] = [
            TranscriptSegment(text=s["text"], start=s["start"], duration=s["duration"])
            for s in segs
        ]

    for item in items:
        vid = item["video_id"]
        examples.append(
            EvalExample(
                comment=item["comment"],
                video_id=vid,
                label_type=item["label_type"],
                expected_start_sec=item.get("expected_start_sec"),
            )
        )
        if "transcript" in item:
            transcripts[vid] = [
                TranscriptSegment(text=s["text"], start=s["start"], duration=s["duration"])
                for s in item["transcript"]
            ]
    return examples, transcripts


def run_eval(dataset_path: Path, *, chunk_duration: float, chunk_overlap: float) -> dict:
    examples, transcripts = _load_dataset(dataset_path)
    provider = FakeEmbeddingProvider()
    predictions: list[Prediction] = []
    for ex in examples:
        segments = transcripts.get(ex.video_id, [])
        result = match_comment(
            ex.comment,
            segments=segments,
            provider=provider,
            chunk_duration_sec=chunk_duration,
            chunk_overlap_sec=chunk_overlap,
            min_chars=10,
        )
        pred_start = None if result.match is None else float(result.match["start"])
        cand_starts = [c.start for c in result.candidates]
        if pred_start is not None and pred_start not in cand_starts:
            cand_starts = [pred_start, *cand_starts]
        predictions.append(
            Prediction(
                method=result.method.value,
                predicted_start_sec=pred_start,
                candidate_starts=cand_starts,
            )
        )
    summary = compute_metrics(examples, predictions)
    return {
        "chunk_duration_sec": chunk_duration,
        "chunk_overlap_sec": chunk_overlap,
        "total": summary.total,
        "within_10": summary.within_10,
        "within_30": summary.within_30,
        "within_60": summary.within_60,
        "top3_within_30": summary.top3_within_30,
        "no_match_precision": summary.no_match_precision,
        "no_match_recall": summary.no_match_recall,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Evaluate comment-moment matching")
    parser.add_argument(
        "--dataset",
        type=Path,
        default=Path(__file__).resolve().parents[3] / "data" / "eval" / "sample_dataset.json",
    )
    parser.add_argument("--chunk-duration", type=float, default=40.0)
    parser.add_argument("--chunk-overlap", type=float, default=20.0)
    parser.add_argument(
        "--ablate",
        action="store_true",
        help="Compare default chunking vs 60/30",
    )
    args = parser.parse_args(argv)

    runs = [run_eval(args.dataset, chunk_duration=args.chunk_duration, chunk_overlap=args.chunk_overlap)]
    if args.ablate:
        runs.append(run_eval(args.dataset, chunk_duration=60.0, chunk_overlap=30.0))

    print(json.dumps(runs, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
