#!/bin/bash

##############################################################################
# Backend Health Check Script
# Usage: ./backend-health.sh [host] [port]
##############################################################################

HOST=${1:-localhost}
PORT=${2:-8080}
ENDPOINT="/actuator/health"
MAX_RETRIES=5
RETRY_INTERVAL=5

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

echo "Checking backend health at $HOST:$PORT$ENDPOINT..."

for i in $(seq 1 $MAX_RETRIES); do
    RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" "http://$HOST:$PORT$ENDPOINT" 2>/dev/null)

    if [ "$RESPONSE" = "200" ]; then
        echo -e "${GREEN}✓ Backend is healthy (HTTP $RESPONSE)${NC}"

        # Get detailed health info
        HEALTH_DATA=$(curl -s "http://$HOST:$PORT$ENDPOINT")
        echo "Health details:"
        echo "$HEALTH_DATA" | jq '.' 2>/dev/null || echo "$HEALTH_DATA"

        exit 0
    else
        echo -e "${RED}✗ Health check failed (HTTP $RESPONSE) - Attempt $i/$MAX_RETRIES${NC}"

        if [ $i -lt $MAX_RETRIES ]; then
            echo "Retrying in ${RETRY_INTERVAL}s..."
            sleep $RETRY_INTERVAL
        fi
    fi
done

echo -e "${RED}✗ Backend health check failed after $MAX_RETRIES attempts${NC}"
exit 1
