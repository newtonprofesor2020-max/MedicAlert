from celery import Celery
from app.core.config import get_settings

settings = get_settings()
celery_app = Celery(
    "medguardian",
    broker=settings.celery_broker_url,
    backend=settings.celery_result_backend,
    include=["app.workers.tasks"],
)
celery_app.conf.timezone = "UTC"
celery_app.conf.beat_schedule = {
    "mark-missed-and-open-incidents-every-minute": {
        "task": "app.workers.tasks.mark_missed_and_open_incidents",
        "schedule": 60.0,
    },
    "process-notification-outbox-every-minute": {
        "task": "app.workers.tasks.process_notification_outbox",
        "schedule": 60.0,
    },
}
