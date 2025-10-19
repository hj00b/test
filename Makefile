# Makefile for managing the application

.PHONY: help dev-up dev-down dev-logs prod-up prod-down prod-logs build test clean

# Default target
help:
	@echo "Available commands:"
	@echo "  make dev-up          - Start development environment"
	@echo "  make dev-down        - Stop development environment"
	@echo "  make dev-logs        - View development logs"
	@echo "  make dev-restart     - Restart development environment"
	@echo "  make prod-up         - Start production environment (Blue)"
	@echo "  make prod-down       - Stop production environment"
	@echo "  make prod-logs       - View production logs"
	@echo "  make build-backend   - Build backend Docker image"
	@echo "  make build-frontend  - Build frontend Docker image"
	@echo "  make test-backend    - Run backend tests"
	@echo "  make test-frontend   - Run frontend tests"
	@echo "  make clean           - Clean up Docker resources"
	@echo "  make deploy-dev      - Deploy to development server"
	@echo "  make deploy-prod     - Deploy to production (Blue-Green)"
	@echo "  make rollback        - Rollback production deployment"

# Development environment
dev-up:
	docker-compose -f docker-compose.dev.yml up -d
	@echo "Development environment started!"
	@echo "Frontend: http://localhost:3000"
	@echo "Backend: http://localhost:8080"
	@echo "Swagger: http://localhost:8080/swagger-ui.html"

dev-down:
	docker-compose -f docker-compose.dev.yml down

dev-logs:
	docker-compose -f docker-compose.dev.yml logs -f

dev-restart:
	docker-compose -f docker-compose.dev.yml restart

dev-backend-logs:
	docker-compose -f docker-compose.dev.yml logs -f backend

dev-frontend-logs:
	docker-compose -f docker-compose.dev.yml logs -f frontend

# Production environment
prod-up:
	docker-compose -f docker-compose.prod.yml up -d
	@echo "Production environment started (Blue)"

prod-down:
	docker-compose -f docker-compose.prod.yml down

prod-logs:
	docker-compose -f docker-compose.prod.yml logs -f

# Build Docker images
build-backend:
	docker build -f docker/backend/Dockerfile.prod -t backend:latest .

build-frontend:
	docker build -f docker/frontend/Dockerfile.prod -t frontend:latest .

build-all: build-backend build-frontend

# Tests
test-backend:
	cd backend && ./gradlew test

test-frontend:
	cd frontend && npm test

test-all: test-backend test-frontend

# Database operations
db-backup:
	bash scripts/backup/db-backup.sh

db-shell:
	docker exec -it dev-postgres psql -U postgres -d appdb

# Health checks
health-backend:
	bash scripts/health-check/backend-health.sh

health-frontend:
	bash scripts/health-check/frontend-health.sh

health-all: health-backend health-frontend

# Deployment
deploy-dev:
	@echo "Deploying to development environment..."
	git pull origin develop
	docker-compose -f docker-compose.dev.yml pull
	docker-compose -f docker-compose.dev.yml up -d
	@echo "Deployment completed!"

deploy-prod:
	@echo "Deploying to production (Blue-Green)..."
	bash scripts/deploy/blue-green-deploy.sh all

rollback:
	@echo "Rolling back production deployment..."
	bash scripts/deploy/rollback.sh all

# Cleanup
clean:
	docker system prune -f
	docker volume prune -f

clean-all:
	docker-compose -f docker-compose.dev.yml down -v
	docker-compose -f docker-compose.prod.yml down -v
	docker system prune -af

# Monitoring
stats:
	docker stats

ps:
	docker ps -a
