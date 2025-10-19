#!/bin/bash

##############################################################################
# Frontend Health Check Script
# Usage: ./frontend-health.sh [host] [port]
##############################################################################

HOST=${1:-localhost}
PORT=${2:-3000}
ENDPOINT="/health"
MAX_RETRIES=5
RETRY_INTERVAL=5

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

echo "Checking frontend health at $HOST:$PORT$ENDPOINT..."

for i in $(seq 1 $MAX_RETRIES); do
    RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" "http://$HOST:$PORT$ENDPOINT" 2>/dev/null)

    if [ "$RESPONSE" = "200" ]; then
        echo -e "${GREEN}✓ Frontend is healthy (HTTP $RESPONSE)${NC}"
        exit 0
    else
        echo -e "${RED}✗ Health check failed (HTTP $RESPONSE) - Attempt $i/$MAX_RETRIES${NC}"

        if [ $i -lt $MAX_RETRIES ]; then
            echo "Retrying in ${RETRY_INTERVAL}s..."
            sleep $RETRY_INTERVAL
        fi
    fi
done

echo -e "${RED}✓ Frontend health check failed after $MAX_RETRIES attempts${NC}"
exit 1
