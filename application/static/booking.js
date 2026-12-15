const workspace = document.getElementById("workspace");
const date = document.getElementById("date");
const startHour = document.getElementById("start_hour");
const duration = document.getElementById("duration");

const bookingButton = document.getElementById("booking-button");
const availabilityMessage = document.getElementById("availability-message");

let currentRequest = null;

const closingHour = 18;


// ==========================================
// Duration management
// ==========================================

function updateDuration() {

    const start = Number(startHour.value);
    const previousDuration = Number(duration.value);
    const maxDuration = closingHour - start;

    duration.innerHTML = "";

    for (let hour = 1; hour <= maxDuration; hour++) {

        const option = document.createElement("option");

        option.value = hour;
        option.textContent = `${hour} hour(s)`;

        duration.appendChild(option);
    }

    duration.value = Math.max(
        1, Math.min(previousDuration, maxDuration)
    );
}


// ==========================================
// Booking summary
// ==========================================

function updateSummary() {

    const selected = workspace.selectedOptions[0];

    const price = Number(selected.dataset.price);
    const capacity = selected.dataset.capacity;

    const start = Number(startHour.value);
    const hours = Number(duration.value);
    const end = start + hours;

    document.getElementById("summary-workspace")
        .textContent = selected.textContent.trim();

    document.getElementById("summary-capacity")
        .textContent = `${capacity} person(s)`;

    document.getElementById("summary-date")
        .textContent = date.value;

    document.getElementById("summary-time")
        .textContent = `${start}:00 - ${end}:00`;

    document.getElementById("summary-rate")
        .textContent = `${price} MAD`;

    document.getElementById("summary-duration")
        .textContent = `${hours} hour(s)`;

    document.getElementById("summary-total")
        .textContent = `${price * hours} MAD`;

    const image = document.getElementById("summary-image");

    image.src = `/static/images/${workspace.value}.jpg`;
    image.alt = selected.textContent.trim();
}


// ==========================================
// Availability verification
// ==========================================

async function checkAvailability() {

    if (currentRequest) {
        currentRequest.abort();
    }

    const controller = new AbortController();
    currentRequest = controller;

    bookingButton.disabled = true;

    availabilityMessage.className = "availability-message";
    availabilityMessage.textContent = "Checking availability...";

    const params = new URLSearchParams({
        workspace: workspace.value,
        date: date.value,
        start_hour: startHour.value,
        duration: duration.value
    });

    try {

        const response = await fetch(
            `/api/availability?${params}`,
            {
                signal: controller.signal,
                cache: "no-store"
            }
        );

        const data = await response.json();

        if (currentRequest !== controller) {
            return;
        }

        if (!response.ok) {

            availabilityMessage.textContent =
                data.error || "Unable to check availability.";

            availabilityMessage.className =
                "availability-message unavailable";

            return;
        }

        if (data.available) {

            availabilityMessage.textContent =
                `${data.available_count} space(s) available.`;

            availabilityMessage.className =
                "availability-message available";

            bookingButton.disabled = false;

        } else {

            availabilityMessage.textContent =
                "No workspace available for this time slot.";

            availabilityMessage.className =
                "availability-message unavailable";
        }

    } catch (error) {

        if (error.name === "AbortError" ||
            currentRequest !== controller) {
            return;
        }

        availabilityMessage.textContent =
            "Booking service temporarily unavailable.";

        availabilityMessage.className =
            "availability-message unavailable";
    }
}


// ==========================================
// Form events
// ==========================================

function refreshBooking() {

    updateDuration();
    updateSummary();
    checkAvailability();
}

[workspace, date, startHour, duration].forEach(element => {

    element.addEventListener("change", refreshBooking);
});

document.getElementById("booking-form")
    .addEventListener("submit", () => {

        bookingButton.disabled = true;
        bookingButton.textContent = "Processing reservation...";
    });


// ==========================================
// Initialization
// ==========================================

refreshBooking();