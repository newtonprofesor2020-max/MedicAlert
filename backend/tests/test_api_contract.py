from app.main import app


def test_required_paths_exist() -> None:
    paths = set(app.openapi()["paths"].keys())
    required = {
        "/api/v1/auth/me",
        "/api/v1/tenants",
        "/api/v1/patients",
        "/api/v1/patients/{patient_id}/medications",
        "/api/v1/medications/{medication_id}/schedules",
        "/api/v1/dose-occurrences/{occurrence_id}/confirm",
        "/api/v1/sync/pull",
        "/api/v1/incidents",
        "/api/v1/dashboard/today",
        "/api/v1/admin/metrics",
    }
    missing = required - paths
    assert not missing
