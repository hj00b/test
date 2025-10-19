#!/bin/bash

##############################################################################
# Blue-Green Deployment Script
# Usage: ./blue-green-deploy.sh [backend|frontend|all]
##############################################################################

set -e

# Configuration
APP_DIR="/opt/app"
HEALTH_CHECK_RETRIES=30
HEALTH_CHECK_INTERVAL=10
ROLLBACK_ENABLED=true

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Get current active color (blue or green)
get_active_color() {
    local service=$1
    if docker ps | grep -q "${service}-blue"; then
        if docker ps | grep -q "${service}-green"; then
            echo "both"
        else
            echo "blue"
        fi
    elif docker ps | grep -q "${service}-green"; then
        echo "green"
    else
        echo "none"
    fi
}

# Get inactive color
get_inactive_color() {
    local active=$1
    if [ "$active" == "blue" ]; then
        echo "green"
    elif [ "$active" == "green" ]; then
        echo "blue"
    else
        echo "blue"  # Default to blue if none is active
    fi
}

# Health check function
health_check() {
    local service=$1
    local port=$2
    local endpoint=$3
    local retries=$HEALTH_CHECK_RETRIES

    log_info "Starting health check for $service on port $port..."

    for i in $(seq 1 $retries); do
        if curl -f -s "http://localhost:$port$endpoint" > /dev/null 2>&1; then
            log_info "Health check passed for $service (attempt $i/$retries)"
            return 0
        else
            log_warn "Health check failed for $service (attempt $i/$retries), retrying in ${HEALTH_CHECK_INTERVAL}s..."
            sleep $HEALTH_CHECK_INTERVAL
        fi
    done

    log_error "Health check failed for $service after $retries attempts"
    return 1
}

# Deploy backend
deploy_backend() {
    log_info "Starting backend deployment..."

    # Get current active environment
    ACTIVE_COLOR=$(get_active_color "prod-backend")
    NEW_COLOR=$(get_inactive_color "$ACTIVE_COLOR")

    log_info "Current active: $ACTIVE_COLOR, Deploying to: $NEW_COLOR"

    # Determine port based on color
    if [ "$NEW_COLOR" == "green" ]; then
        NEW_PORT=8081
        COMPOSE_FILE="docker-compose.prod.green.yml"
    else
        NEW_PORT=8080
        COMPOSE_FILE="docker-compose.prod.yml"
    fi

    # Pull latest image
    log_info "Pulling latest backend image..."
    export IMAGE_TAG=${IMAGE_TAG:-latest}
    docker-compose -f $COMPOSE_FILE pull backend-$NEW_COLOR

    # Start new environment
    log_info "Starting backend-$NEW_COLOR..."
    docker-compose -f $COMPOSE_FILE up -d backend-$NEW_COLOR

    # Health check
    if ! health_check "backend-$NEW_COLOR" "$NEW_PORT" "/actuator/health"; then
        log_error "Health check failed for backend-$NEW_COLOR"

        if [ "$ROLLBACK_ENABLED" == "true" ]; then
            log_warn "Rolling back..."
            docker-compose -f $COMPOSE_FILE down backend-$NEW_COLOR
        fi

        exit 1
    fi

    # Update Nginx configuration to point to new backend
    log_info "Updating Nginx configuration..."
    sed -i "s/backend-${ACTIVE_COLOR}/backend-${NEW_COLOR}/g" /etc/nginx/nginx.conf

    # Reload Nginx
    log_info "Reloading Nginx..."
    nginx -t && nginx -s reload

    # Wait for traffic to drain from old backend
    log_info "Waiting for traffic to drain (60s)..."
    sleep 60

    # Stop old backend
    if [ "$ACTIVE_COLOR" != "none" ]; then
        log_info "Stopping backend-$ACTIVE_COLOR..."
        docker-compose -f $COMPOSE_FILE stop backend-$ACTIVE_COLOR
        docker-compose -f $COMPOSE_FILE rm -f backend-$ACTIVE_COLOR
    fi

    log_info "Backend deployment completed successfully!"
}

# Deploy frontend
deploy_frontend() {
    log_info "Starting frontend deployment..."

    # Get current active environment
    ACTIVE_COLOR=$(get_active_color "prod-frontend")
    NEW_COLOR=$(get_inactive_color "$ACTIVE_COLOR")

    log_info "Current active: $ACTIVE_COLOR, Deploying to: $NEW_COLOR"

    # Determine port
    if [ "$NEW_COLOR" == "green" ]; then
        NEW_PORT=3001
        COMPOSE_FILE="docker-compose.prod.green.yml"
    else
        NEW_PORT=3000
        COMPOSE_FILE="docker-compose.prod.yml"
    fi

    # Pull latest image
    log_info "Pulling latest frontend image..."
    export IMAGE_TAG=${IMAGE_TAG:-latest}
    docker-compose -f $COMPOSE_FILE pull frontend-$NEW_COLOR

    # Start new environment
    log_info "Starting frontend-$NEW_COLOR..."
    docker-compose -f $COMPOSE_FILE up -d frontend-$NEW_COLOR

    # Health check
    if ! health_check "frontend-$NEW_COLOR" "$NEW_PORT" "/health"; then
        log_error "Health check failed for frontend-$NEW_COLOR"

        if [ "$ROLLBACK_ENABLED" == "true" ]; then
            log_warn "Rolling back..."
            docker-compose -f $COMPOSE_FILE down frontend-$NEW_COLOR
        fi

        exit 1
    fi

    # Update Nginx
    log_info "Updating Nginx configuration..."
    sed -i "s/frontend-${ACTIVE_COLOR}/frontend-${NEW_COLOR}/g" /etc/nginx/nginx.conf
    nginx -t && nginx -s reload

    # Wait and stop old frontend
    log_info "Waiting for traffic to drain (30s)..."
    sleep 30

    if [ "$ACTIVE_COLOR" != "none" ]; then
        log_info "Stopping frontend-$ACTIVE_COLOR..."
        docker-compose -f $COMPOSE_FILE stop frontend-$ACTIVE_COLOR
        docker-compose -f $COMPOSE_FILE rm -f frontend-$ACTIVE_COLOR
    fi

    log_info "Frontend deployment completed successfully!"
}

# Main deployment logic
main() {
    cd $APP_DIR

    SERVICE=${1:-all}

    case $SERVICE in
        backend)
            deploy_backend
            ;;
        frontend)
            deploy_frontend
            ;;
        all)
            deploy_backend
            deploy_frontend
            ;;
        *)
            log_error "Invalid service: $SERVICE"
            echo "Usage: $0 [backend|frontend|all]"
            exit 1
            ;;
    esac

    log_info "Deployment completed successfully!"
    log_info "Cleaning up old Docker images..."
    docker system prune -f

    # Send notification (optional)
    # curl -X POST -H 'Content-type: application/json' \
    #   --data '{"text":"Deployment completed successfully"}' \
    #   $SLACK_WEBHOOK_URL
}

# Run main function
main "$@"
