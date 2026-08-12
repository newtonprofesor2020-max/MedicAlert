.PHONY: up down migrate seed test lint openapi logs backend-shell

up:
	docker compose up --build

down:
	docker compose down -v

migrate:
	docker compose run --rm backend alembic upgrade head

seed:
	docker compose run --rm backend python -m app.scripts.seed

test:
	docker compose run --rm backend pytest -q

lint:
	docker compose run --rm backend ruff check app tests

openapi:
	docker compose run --rm backend python -m app.scripts.export_openapi

logs:
	docker compose logs -f --tail=150

backend-shell:
	docker compose run --rm backend bash
