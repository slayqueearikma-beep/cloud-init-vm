async function checkHealth() {
  const statusEl = document.getElementById("health-status");
  const weakSection = document.getElementById("weak-apps-section");
  try {
    const res = await fetch("/api/health");
    const data = await res.json();
    statusEl.textContent = `Profile: ${data.profile || "unknown"} | DB: ${data.database || "unknown"}`;
    if (data.profile === "weak") {
      weakSection.style.display = "block";
      const host = window.location.hostname;
      document.getElementById("juice-link").href = `http://${host}:8443`;
      document.getElementById("dvwa-link").href = `http://${host}:8444`;
    } else {
      weakSection.style.display = "none";
    }
  } catch (err) {
    statusEl.textContent = `Backend unreachable: ${err.message}`;
  }
}

document.getElementById("refresh-health").addEventListener("click", checkHealth);

document.getElementById("login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const out = document.getElementById("login-result");
  const username = document.getElementById("username").value;
  const password = document.getElementById("password").value;
  try {
    const res = await fetch("/api/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username, password }),
    });
    const data = await res.json();
    out.textContent = JSON.stringify(data, null, 2);
  } catch (err) {
    out.textContent = err.message;
  }
});

document.getElementById("fetch-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const out = document.getElementById("fetch-result");
  const url = document.getElementById("fetch-url").value;
  try {
    const res = await fetch("/api/fetch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ url }),
    });
    const data = await res.json();
    out.textContent = JSON.stringify(data, null, 2);
  } catch (err) {
    out.textContent = err.message;
  }
});

checkHealth();
