#!/bin/bash

cd /home/container

echo "========================================"
echo "          MC AUTO VOTER"
echo "========================================"

echo "Python version:"
python --version

echo ""

# Internal Docker IP
INTERNAL_IP=$(ip route get 1 2>/dev/null | awk '{print $(NF-2);exit}')
export INTERNAL_IP

# Install Python dependencies
if [ -f "/home/container/requirements.txt" ]; then
    echo "Installing Python dependencies..."
    python -m pip install --user -r /home/container/requirements.txt

    if [ $? -ne 0 ]; then
        echo "ERROR: Failed to install Python dependencies."
        exit 1
    fi

    echo "Python dependencies installed."
else
    echo "ERROR: requirements.txt not found!"
    exit 1
fi

echo ""

# Check startup command
if [ -z "${STARTUP}" ]; then
    echo "ERROR: STARTUP variable is empty!"
    exit 1
fi

# Replace Pterodactyl startup variables
MODIFIED_STARTUP=$(echo -e "${STARTUP}" \
    | sed -e 's/{{/${/g' -e 's/}}/}/g')

echo "Startup command:"
echo ":/home/container$ ${MODIFIED_STARTUP}"

echo ""
echo "========================================"
echo "          STARTING APPLICATION"
echo "========================================"

# Run application
exec bash -c "${MODIFIED_STARTUP}"
