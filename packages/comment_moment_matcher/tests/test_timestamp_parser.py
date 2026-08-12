from comment_moment_matcher.matching.timestamp_parser import parse_explicit_timestamp


def test_clock_mm_ss():
    hit = parse_explicit_timestamp("4:32 this was hilarious")
    assert hit is not None
    assert hit.start_sec == 272


def test_clock_hh_mm_ss():
    hit = parse_explicit_timestamp("watch 1:02:35 carefully")
    assert hit is not None
    assert hit.start_sec == 3755


def test_at_phrase():
    hit = parse_explicit_timestamp("at 4:20 something happens")
    assert hit is not None
    assert hit.start_sec == 260


def test_around_minutes():
    hit = parse_explicit_timestamp("around 10 minutes in")
    assert hit is not None
    assert hit.start_sec == 600


def test_no_timestamp():
    assert parse_explicit_timestamp("this was hilarious") is None
