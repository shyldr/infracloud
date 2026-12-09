#!/usr/bin/env bash
# Test script voor flask_app_login.py (curl). De app moet draaien.
# Gebruik:  bash test_script_flask_app_login.sh [host]   (standaard 127.0.0.1)
HOST="${1:-127.0.0.1}"
URL="https://$HOST:5555"
# -k / --insecure: self-signed certificaat niet verifiëren
INSECURE_USER="ABCDEFG"
INSECURE_PW="123456789"
SECURE_USER="RMNOPQR"
SECURE_PW="123456789"

echo "Deleting all test records"
curl -sk -X DELETE "$URL/delete/all"

echo "Creating new user v1 insecure"
curl -sk -X POST -F "username=$INSECURE_USER" -F "password=$INSECURE_PW" "$URL/signup/v1"
echo "Testing login v1"
curl -sk -X POST -F "username=$INSECURE_USER" -F "password=$INSECURE_PW" "$URL/login/v1"

echo "Creating new user v2 secure"
curl -sk -X POST -F "username=$SECURE_USER" -F "password=$SECURE_PW" "$URL/signup/v2"
echo "Testing login v2"
curl -sk -X POST -F "username=$SECURE_USER" -F "password=$SECURE_PW" "$URL/login/v2"
echo "Testing login v2 with wrong password"
curl -sk -X POST -F "username=$SECURE_USER" -F "password=wrong" "$URL/login/v2"
