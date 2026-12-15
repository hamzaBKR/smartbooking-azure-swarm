import os
import socket
import json
import uuid
import secrets
import hmac

from pathlib import Path
from datetime import datetime, date, timedelta
from zoneinfo import ZoneInfo

import redis

from flask import (
    Flask,
    render_template,
    request,
    redirect,
    url_for,
    session,
    jsonify,
    flash
)

from flask_wtf.csrf import CSRFProtect


# ==========================================
# Application configuration
# ==========================================

app = Flask(__name__)

APP_VERSION = os.getenv("APP_VERSION", "v1.0")
HOSTNAME = socket.gethostname()
TIMEZONE = ZoneInfo("Africa/Casablanca")

OPENING_HOUR = 9
CLOSING_HOUR = 18


# ==========================================
# Secrets management
# ==========================================

def read_secret(name):
    path = Path("/run/secrets") / name
    return path.read_text().strip()


app.secret_key = read_secret("flask_secret_key")

ADMIN_PASSWORD = read_secret("admin_password")
ADMIN_USERNAME = os.getenv("ADMIN_USERNAME", "admin")

csrf = CSRFProtect(app)

app.config.update(
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    SESSION_COOKIE_SECURE=os.getenv("COOKIE_SECURE") == "true"
)


# ==========================================
# Redis connection
# ==========================================

db = redis.Redis(
    host=os.getenv("REDIS_HOST", "redis"),
    port=int(os.getenv("REDIS_PORT", "6379")),
    password=read_secret("redis_password"),
    decode_responses=True,
    socket_connect_timeout=3,
    socket_timeout=3
)


# ==========================================
# Workspace catalog
# ==========================================

WORKSPACES = {
    "hot-desk": {
        "name": "Hot Desk",
        "price": 20,
        "capacity": 1,
        "units": [
            "HD-01",
            "HD-02",
            "HD-03",
            "HD-04",
            "HD-05"
        ],
        "description": "Flexible desk in a shared workspace."
    },

    "private-office": {
        "name": "Private Office",
        "price": 50,
        "capacity": 2,
        "units": [
            "PO-01",
            "PO-02"
        ],
        "description": "Quiet and fully equipped private office."
    },

    "meeting-room": {
        "name": "Meeting Room",
        "price": 100,
        "capacity": 6,
        "units": [
            "MR-01",
            "MR-02"
        ],
        "description": "Professional meeting room for your team."
    },

    "workshop-room": {
        "name": "Workshop Room",
        "price": 150,
        "capacity": 15,
        "units": [
            "WR-01"
        ],
        "description": "Spacious room for training and workshops."
    }
}