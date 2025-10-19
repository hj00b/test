#!/bin/bash

##############################################################################
# Rollback Script for Blue-Green Deployment
# Usage: ./rollback.sh [backend|frontend|all]
##############################################################################

set -e

APP_DIR="/opt/app"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Get currently running color
get_running_color() {
    local service=$1
    if docker ps | grep -q "${service}-blue"; then
        echo "blue"
    elif docker ps | grep -q "${service}-green"; then
        echo "green"
    else
        echo "none"
    fi
}

# Get stopped color (the one to rollback to)
get_rollback_color() {
    local current=$1
    if [ "$current" == "blue" ]; then
        echo "green"
    else
        echo "blue"
    fi
}

rollback_backend() {
    log_info "Rolling back backend..."

    CURRENT_COLOR=$(get_running_color "prod-backend")

    if [ "$CURRENT_COLOR" == "none" ]; then
        log_error "No running backend found!"
        exit 1
    fi

    ROLLBACK_COLOR=$(get_rollback_color "$CURRENT_COLOR")

    log_info "Current: $CURRENT_COLOR, Rolling back to: $ROLLBACK_COLOR"

    # Start old version
    if [ "$ROLLBACK_COLOR" == "green" ]; then
        COMPOSE_FILE="docker-compose.prod.green.yml"
    else
        COMPOSE_FILE="docker-compose.prod.yml"
    fi

    docker-compose -f $COMPOSE_FILE up -d backend-$ROLLBACK_COLOR

    # Update Nginx
    sed -i "s/backend-${CURRENT_COLOR}/backend-${ROLLBACK_COLOR}/g" /etc/nginx/nginx.conf
    nginx -s reload

    # Stop current
    docker-compose -f $COMPOSE_FILE stop backend-$CURRENT_COLOR

    log_info "Backend rolled back to $ROLLBACK_COLOR"
}

rollback_frontend() {
    log_info "Rolling back frontend..."

    CURRENT_COLOR=$(get_running_color "prod-frontend")

    if [ "$CURRENT_COLOR" == "none" ]; then
        log_error "No running frontend found!"
        exit 1
    fi

    ROLLBACK_COLOR=$(get_rollback_color "$CURRENT_COLOR")

    log_info "Current: $CURRENT_COLOR, Rolling back to: $ROLLBACK_COLOR"

    if [ "$ROLLBACK_COLOR" == "green" ]; then
        COMPOSE_FILE="docker-compose.prod.green.yml"
    else
        COMPOSE_FILE="docker-compose.prod.yml"
    fi

    docker-compose -f $COMPOSE_FILE up -d frontend-$ROLLBACK_COLOR

    sed -i "s/frontend-${CURRENT_COLOR}/frontend-${ROLLBACK_COLOR}/g" /etc/nginx/nginx.conf
    nginx -s reload

    docker-compose -f $COMPOSE_FILE stop frontend-$CURRENT_COLOR

    log_info "Frontend rolled back to $ROLLBACK_COLOR"
}

main() {
    cd $APP_DIR

    SERVICE=${1:-all}

    case $SERVICE in
        backend)
            rollback_backend
            ;;
        frontend)
            rollback_frontend
            ;;
        all)
            rollback_backend
            rollback_frontend
            ;;
        *)
            log_error "Invalid service: $SERVICE"
            echo "Usage: $0 [backend|frontend|all]"
            exit 1
            ;;
    esac

    log_info "Rollback completed!"
}

main "$@"
