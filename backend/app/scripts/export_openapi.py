import json
from pathlib import Path
from fastapi.encoders import jsonable_encoder
from app.main import app

output = Path(__file__).resolve().parents[3] / "docs" / "openapi.json"
output.write_text(json.dumps(jsonable_encoder(app.openapi()), ensure_ascii=False, indent=2), encoding="utf-8")
print(f"OpenAPI exportado en {output}")
