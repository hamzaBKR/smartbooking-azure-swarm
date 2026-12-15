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


# ==========================================
# Booking slot management
# ==========================================

def generate_slots(start_hour, duration):
    return list(range(start_hour, start_hour + duration))


def generate_slot_key(unit, booking_date, hour):
    return f"slot:{unit}:{booking_date}:{hour:02d}"


def calculate_price(workspace_type, duration):
    return WORKSPACES[workspace_type]["price"] * duration


# ==========================================
# Booking validation
# ==========================================

def validate_booking(workspace_type, booking_date,
                     start_hour, duration):

    if workspace_type not in WORKSPACES:
        return False, "Invalid workspace type."

    try:
        selected_date = date.fromisoformat(booking_date)
    except ValueError:
        return False, "Invalid booking date."

    now = datetime.now(TIMEZONE)

    if selected_date < now.date():
        return False, "Booking date cannot be in the past."

    if duration < 1:
        return False, "Minimum booking duration is one hour."

    if start_hour < OPENING_HOUR:
        return False, "The coworking space opens at 9 AM."

    if start_hour + duration > CLOSING_HOUR:
        return False, "The coworking space closes at 6 PM."

    if selected_date == now.date():
        if start_hour <= now.hour:
            return False, "Please select a future time slot."

    return True, None

# ==========================================
# Workspace availability
# ==========================================

def is_unit_available(unit, booking_date,
                      start_hour, duration):

    slots = generate_slots(start_hour, duration)

    keys = [
        generate_slot_key(unit, booking_date, hour)
        for hour in slots
    ]

    values = db.mget(keys)

    return all(value is None for value in values)


def get_available_units(workspace_type, booking_date,
                        start_hour, duration):

    available_units = []

    for unit in WORKSPACES[workspace_type]["units"]:

        if is_unit_available(
            unit, booking_date, start_hour, duration
        ):
            available_units.append(unit)

    return available_units


# ==========================================
# Atomic booking - Redis Lua script
# ==========================================

BOOKING_SCRIPT = """
for i = 1, #KEYS do
    if redis.call("EXISTS", KEYS[i]) == 1 then
        return 0
    end
end

local entries = {}

for i = 1, #KEYS - 1 do
    table.insert(entries, KEYS[i])
    table.insert(entries, ARGV[1])
end

table.insert(entries, KEYS[#KEYS])
table.insert(entries, ARGV[2])

redis.call("MSET", unpack(entries))

return 1
"""
atomic_booking = db.register_script(BOOKING_SCRIPT)

def reserve_unit(unit, booking_date, start_hour,
                 duration, booking):

    slots = generate_slots(start_hour, duration)

    keys = [
        generate_slot_key(unit, booking_date, hour)
        for hour in slots
    ]

    keys.append(f"booking:{booking['reference']}")

    result = atomic_booking(
        keys=keys,
        args=[
            booking["reference"],
            json.dumps(booking)
        ]
    )

    return result == 1

# ==========================================
# Booking creation
# ==========================================

def create_booking(workspace_type, booking_date,
                   start_hour, duration, customer_name,
                   customer_email):

    valid, error = validate_booking(
        workspace_type,
        booking_date,
        start_hour,
        duration
    )

    if not valid:
        return None, error

    reference = f"SB-{uuid.uuid4().hex.upper()}"

    for unit in WORKSPACES[workspace_type]["units"]:

        booking = {
            "reference": reference,
            "workspace_type": workspace_type,
            "workspace_name": WORKSPACES[workspace_type]["name"],
            "unit": unit,
            "customer_name": customer_name,
            "customer_email": customer_email,
            "date": booking_date,
            "start_hour": start_hour,
            "end_hour": start_hour + duration,
            "duration": duration,
            "total_price": calculate_price(
                workspace_type, duration
            ),
            "status": "confirmed",
            "created_at": datetime.now(TIMEZONE).isoformat()
        }

        if reserve_unit(
            unit, booking_date, start_hour,
            duration, booking
        ):
            return booking, None

    return None, "No workspace available for this time slot."


# ==========================================
# Application routes
# ==========================================

@app.route("/", methods=["GET"])
def home():

    return render_template(
        "index.html",
        workspaces=WORKSPACES,
        version=APP_VERSION
    )

@app.route("/booking", methods=["GET"])
def booking_page():

    selected_workspace = request.args.get(
        "workspace", "hot-desk"
    )

    if selected_workspace not in WORKSPACES:
        selected_workspace = "hot-desk"

    return render_template(
        "booking.html",
        workspaces=WORKSPACES,
        selected_workspace=selected_workspace,
        today=datetime.now(TIMEZONE).date().isoformat(),
        opening_hour=OPENING_HOUR,
        closing_hour=CLOSING_HOUR,
        version=APP_VERSION
    )

@app.route("/api/availability", methods=["GET"])
def availability():

    workspace_type = request.args.get("workspace", "")
    booking_date = request.args.get("date", "")

    try:
        start_hour = int(request.args.get("start_hour", ""))
        duration = int(request.args.get("duration", ""))
    except ValueError:
        return jsonify({
            "error": "Invalid time or duration."
        }), 400

    valid, error = validate_booking(
        workspace_type,
        booking_date,
        start_hour,
        duration
    )

    if not valid:
        return jsonify({"error": error}), 400

    try:
        units = get_available_units(
            workspace_type,
            booking_date,
            start_hour,
            duration
        )

        return jsonify({
            "available": len(units) > 0,
            "available_count": len(units),
            "total_price": calculate_price(
                workspace_type, duration
            ),
            "currency": "MAD"
        })

    except redis.RedisError:
        return jsonify({
            "error": "Booking service temporarily unavailable."
        }), 503

@app.route("/book", methods=["POST"])
def book():

    workspace_type = request.form.get("workspace", "")
    booking_date = request.form.get("date", "")
    customer_name = request.form.get("customer_name", "").strip()
    customer_email = request.form.get("customer_email", "").strip()

    try:
        start_hour = int(request.form.get("start_hour", ""))
        duration = int(request.form.get("duration", ""))
    except ValueError:
        flash("Invalid time or duration.", "error")
        return redirect(url_for("booking_page"))

    if not customer_name or len(customer_name) > 100:
        flash("Please enter a valid name.", "error")
        return redirect(url_for("booking_page"))

    if (
        customer_email.count("@") != 1
        or not all(customer_email.split("@"))
        or len(customer_email) > 254
        or any(c.isspace() for c in customer_email)
    ):
        flash("Please enter a valid email address.", "error")
        return redirect(url_for("booking_page"))

    try:
        booking, error = create_booking(
            workspace_type,
            booking_date,
            start_hour,
            duration,
            customer_name,
            customer_email
        )

        if booking is None:
            flash(error, "error")

            return redirect(url_for(
                "booking_page",
                workspace=workspace_type
            ))

        return render_template(
            "confirmation.html",
            booking=booking,
            version=APP_VERSION
        )

    except redis.RedisError:
        flash(
            "Booking service temporarily unavailable.",
            "error"
        )

        return redirect(url_for("booking_page"))



@app.route("/login", methods=["GET", "POST"])
def login():

    if session.get("authenticated"):
        return redirect(url_for("dashboard"))

    if request.method == "POST":

        username = request.form.get("username", "")
        password = request.form.get("password", "")

        username_valid = hmac.compare_digest(
            username.encode("utf-8"),
            ADMIN_USERNAME.encode("utf-8")
        )

        password_valid = hmac.compare_digest(
            password.encode("utf-8"),
            ADMIN_PASSWORD.encode("utf-8")
        )

        if username_valid and password_valid:

            session.clear()
            session["authenticated"] = True

            return redirect(url_for("dashboard"))

        flash("Invalid username or password.", "error")

    return render_template(
        "login.html",
        version=APP_VERSION
    )

@app.route("/dashboard", methods=["GET"])
def dashboard():

    if not session.get("authenticated"):
        return redirect(url_for("login"))

    bookings = []

    try:
        for key in db.scan_iter(match="booking:*"):

            value = db.get(key)

            if value:
                bookings.append(json.loads(value))

        bookings.sort(
            key=lambda booking: booking["created_at"],
            reverse=True
        )

        total_bookings = len(bookings)

        total_revenue = sum(
            booking["total_price"]
            for booking in bookings
        )

        total_hours = sum(
            booking["duration"]
            for booking in bookings
        )

        today = datetime.now(TIMEZONE).date().isoformat()

        today_bookings = sum(
            1 for booking in bookings
            if booking["date"] == today
        )

        return render_template(
            "dashboard.html",
            bookings=bookings,
            total_bookings=total_bookings,
            total_revenue=total_revenue,
            total_hours=total_hours,
            today_bookings=today_bookings,
            version=APP_VERSION
        )

    except redis.RedisError:
        return "Booking service temporarily unavailable.", 503

@app.route("/logout", methods=["POST"])
def logout():

    session.clear()

    return redirect(url_for("login"))

@app.route("/health", methods=["GET"])
def health():

    try:
        db.ping()

        return jsonify({
            "status": "healthy",
            "redis": "connected"
        }), 200

    except redis.RedisError:

        return jsonify({
            "status": "unhealthy",
            "redis": "disconnected"
        }), 503


@app.route("/api/info", methods=["GET"])
def info():

    return jsonify({
        "application": "SmartBooking",
        "version": APP_VERSION,
        "hostname": HOSTNAME
    })


# ==========================================
# Application entry point
# ==========================================

if __name__ == "__main__":

    app.run(
        host="0.0.0.0",
        port=5000,
        debug=False
    )

