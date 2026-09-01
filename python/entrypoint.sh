#!/bin/bash

cd /home/container

echo "========================================"
echo "          MC AUTO VOTER"
echo "========================================"

echo "Python version:"
python --version

echo ""

INTERNAL_IP=$(ip route get 1 2>/dev/null | awk '{print $(NF-2);exit}')
export INTERNAL_IP

if [ -z "${STARTUP}" ]; then
    echo "ERROR: STARTUP variable is empty!"
    exit 1
fi

MODIFIED_STARTUP=$(echo -e "${STARTUP}" \
    | sed -e 's/{{/${/g' -e 's/}}/}/g')

echo "Startup command:"
echo ":/home/container$ ${MODIFIED_STARTUP}"

echo ""
echo "========================================"
echo "          STARTING APPLICATION"
echo "========================================"

exec bash -c "${MODIFIED_STARTUP}"
