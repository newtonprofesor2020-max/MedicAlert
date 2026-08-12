from datetime import date, time
from app.api.v1.routes import occurrence_window_from_schedule


def test_daily_occurrence_preview_generates_items() -> None:
    items = occurrence_window_from_schedule(
        {
            "timezone": "UTC",
            "recurrence_type": "daily",
            "recurrence_rule": {},
            "local_time": time(9, 0),
            "valid_from": date.today(),
            "valid_until": date.today(),
        },
        days=1,
    )
    assert len(items) == 1
