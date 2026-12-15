"""Practice Client API request: het curl-testscript omgezet naar Python (requests).

    curl -X POST  -> requests.post()      curl -X DELETE -> requests.delete()
    curl -F       -> data={...}

Gebruik:  python test_client_flask_app_login.py [host] [poort]     (standaard 127.0.0.1 5051)
"""
import sys

import requests

HOST = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
PORT = sys.argv[2] if len(sys.argv) > 2 else "5051"
URL = f"http://{HOST}:{PORT}"

INSECURE_USER, INSECURE_PW = "ABCDEFG", "123456789"
SECURE_USER, SECURE_PW = "RMNOPQR", "123456789"


def call(method, path, **data):
    r = requests.request(method, URL + path, data=data or None, timeout=10)
    print(f"{method:6} {path:12} -> {r.status_code}  {r.text.strip()}")
    return r


print("Deleting all test records")
call("DELETE", "/delete/all")

print("Creating new user v1 insecure")
call("POST", "/signup/v1", username=INSECURE_USER, password=INSECURE_PW)
print("Testing login v1")
call("POST", "/login/v1", username=INSECURE_USER, password=INSECURE_PW)

print("Creating new user v2 secure")
call("POST", "/signup/v2", username=SECURE_USER, password=SECURE_PW)
print("Testing login v2")
call("POST", "/login/v2", username=SECURE_USER, password=SECURE_PW)
print("Testing login v2 with wrong password")
call("POST", "/login/v2", username=SECURE_USER, password="wrong")
