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

echo "Installing Python dependencies..."

if [ ! -f "requirements.txt" ]; then
    echo "ERROR: requirements.txt not found!"
    exit 1
fi

python -m pip install --user -r requirements.txt

if [ $? -ne 0 ]; then
    echo "ERROR: Failed to install Python dependencies."
    exit 1
fi

echo ""
echo "Python dependencies installed."

echo ""
echo "Checking Playwright..."

if python -c "import playwright" >/dev/null 2>&1; then
    echo "Playwright: OK"
else
    echo "ERROR: Playwright is not installed!"
    exit 1
fi

echo ""
echo "Checking Patchright..."

if python -c "import patchright" >/dev/null 2>&1; then
    echo "Patchright: OK"
else
    echo "ERROR: Patchright is not installed!"
    exit 1
fi

echo ""
echo "========================================"
echo "          STARTING APPLICATION"
echo "========================================"

if [ -z "${STARTUP}" ]; then
    echo "ERROR: STARTUP variable is empty!"
    exit 1
fi

MODIFIED_STARTUP=$(echo -e "${STARTUP}" \
    | sed -e 's/{{/${/g' -e 's/}}/}/g')

echo "Startup command:"
echo ":/home/container$ ${MODIFIED_STARTUP}"

echo "========================================"

exec bash -c "${MODIFIED_STARTUP}"
