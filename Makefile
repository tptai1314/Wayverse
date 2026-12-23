# =============================================================================
# Makefile: 3D Digital Twin Indoor Navigation Platform Monorepo
# =============================================================================

.PHONY: help up down restart logs run-api run-worker clean

help:
	@echo "Lenh kha dung:"
	@echo "  make up          - Khoi chay ha tang backend (PostGIS, MinIO, Redis, Core API) qua Docker"
	@echo "  make down        - Dung ha tang Docker"
	@echo "  make logs        - Xem log ha tang Docker"
	@echo "  make run-api     - Chay Go Core API Server tren may cuc bo"
	@echo "  make run-worker  - Chay Python BIM Processing Worker tren may cuc bo"
	@echo "  make clean       - Xoa du lieu tam va cache"

up:
	docker compose -f infra/docker/docker-compose.yml up -d

down:
	docker compose -f infra/docker/docker-compose.yml down

logs:
	docker compose -f infra/docker/docker-compose.yml logs -f

run-api:
	cd services/core-api && go run cmd/server/main.go

run-worker:
	cd services/bim-worker && python src/main.py

clean:
	docker compose -f infra/docker/docker-compose.yml down -v
