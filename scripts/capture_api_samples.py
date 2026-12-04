import json
import os
import requests

BASE_URL = "http://localhost:8000"
API_PREFIX = "/api/v1"
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(__file__)), "docs", "api_samples")
os.makedirs(OUT_DIR, exist_ok=True)

def save_sample(name, data):
    path = os.path.join(OUT_DIR, f"{name}.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    print(f"Saved: {name}.json")

print("Starting API Sampling...")

# 1. Health Endpoints
r = requests.get(f"{BASE_URL}/")
save_sample("health_root", r.json())

r = requests.get(f"{BASE_URL}/health")
save_sample("health_check", r.json())

# 2. Auth - Error Cases
r = requests.post(f"{BASE_URL}{API_PREFIX}/auth/login", json={"identifier": "admin@raahai.org", "password": "WrongPassword"})
save_sample("auth_login_error_401", {"status_code": r.status_code, "body": r.json()})

r = requests.post(f"{BASE_URL}{API_PREFIX}/auth/login", json={"identifier": "nonexistent@raahai.org", "password": "User@123"})
save_sample("auth_login_not_found_401", {"status_code": r.status_code, "body": r.json()})

r = requests.post(f"{BASE_URL}{API_PREFIX}/auth/login", json={"identifier": ""}) # missing password -> 422
save_sample("auth_login_validation_422", {"status_code": r.status_code, "body": r.json()})

# 3. Log in with all 4 seed accounts
def login(ident, pwd):
    res = requests.post(f"{BASE_URL}{API_PREFIX}/auth/login", json={"identifier": ident, "password": pwd})
    if res.status_code != 200:
        raise Exception(f"Login failed for {ident}: {res.text}")
    return res.json()

admin_auth = login("admin@raahai.org", "Admin@123")
save_sample("auth_login_admin", admin_auth)

reception_auth = login("reception@raahai.org", "Reception@123")
save_sample("auth_login_reception", reception_auth)

volunteer_auth = login("tariq.vol@raahai.org", "Volunteer@123")
save_sample("auth_login_volunteer", volunteer_auth)

applicant_auth = login("+923001112233", "User@123")
save_sample("auth_login_applicant", applicant_auth)

admin_headers = {"Authorization": f"Bearer {admin_auth['access_token']}"}
reception_headers = {"Authorization": f"Bearer {reception_auth['access_token']}"}
volunteer_headers = {"Authorization": f"Bearer {volunteer_auth['access_token']}"}
applicant_headers = {"Authorization": f"Bearer {applicant_auth['access_token']}"}

# 4. Token Refresh
r = requests.post(f"{BASE_URL}{API_PREFIX}/auth/refresh", json={"refresh_token": applicant_auth["refresh_token"]})
save_sample("auth_refresh_success", r.json())

# 5. Users /me
r = requests.get(f"{BASE_URL}{API_PREFIX}/users/me", headers=applicant_headers)
save_sample("users_me_applicant", r.json())

r = requests.patch(f"{BASE_URL}{API_PREFIX}/users/me", headers=applicant_headers, json={"city": "Karachi South"})
save_sample("users_me_patch", r.json())

# 6. Admin User Management
r = requests.get(f"{BASE_URL}{API_PREFIX}/users", headers=admin_headers, params={"limit": 10})
save_sample("admin_users_list", r.json())

# 403 Forbidden check: Applicant accessing admin endpoint
r = requests.get(f"{BASE_URL}{API_PREFIX}/users", headers=applicant_headers)
save_sample("error_403_forbidden", {"status_code": r.status_code, "body": r.json()})

# 7. Dashboard Summary (Reception/Admin)
r = requests.get(f"{BASE_URL}{API_PREFIX}/dashboard/summary", headers=reception_headers)
save_sample("dashboard_summary", r.json())

# 8. Volunteer Directory
r = requests.get(f"{BASE_URL}{API_PREFIX}/volunteers", headers=reception_headers)
save_sample("volunteers_list", r.json())
vols_data = r.json()
first_vol_id = vols_data["data"][0]["id"] if vols_data.get("data") else None

if first_vol_id:
    r = requests.get(f"{BASE_URL}{API_PREFIX}/volunteers/{first_vol_id}", headers=reception_headers)
    save_sample("volunteer_detail", r.json())

# 9. Applicant submit application
app_payload = {
    "applicant_name": "Fatima Zahra",
    "phone": "+923009988771",
    "location_text": "Sector 4, North Karachi",
    "crisis_type": "food",
    "family_size": 5,
    "income_monthly": 0,
    "description": "راشن بالکل ختم ہے اور بچے بھوکے ہیں۔ فوری مدد درکار ہے۔",
    "raw_input": "Fatima Zahra, +923009988771, North Karachi, Food ration needed"
}
r = requests.post(f"{BASE_URL}{API_PREFIX}/applications", headers=applicant_headers, json=app_payload)
save_sample("applicant_submit_application", r.json())
app_res = r.json()
app_id = app_res.get("application_id") or app_res.get("id")

# 10. Applicant My Cases & Detail
r = requests.get(f"{BASE_URL}{API_PREFIX}/applications/my", headers=applicant_headers)
save_sample("applicant_my_applications", r.json())

if app_id:
    r = requests.get(f"{BASE_URL}{API_PREFIX}/applications/{app_id}", headers=applicant_headers)
    save_sample("applicant_application_detail", r.json())

# 11. Reception Applications Queue & Detail
r = requests.get(f"{BASE_URL}{API_PREFIX}/reception/applications", headers=reception_headers)
save_sample("reception_applications_queue", r.json())

if app_id:
    r = requests.get(f"{BASE_URL}{API_PREFIX}/reception/applications/{app_id}", headers=reception_headers)
    save_sample("reception_application_detail", r.json())

# 12. Reception Walk-In Application
walkin_payload = {
    "applicant_name": "Kamran Akmal",
    "phone": "+923005544332",
    "location_text": "Korangi Crossing, Karachi",
    "crisis_type": "medical",
    "family_size": 4,
    "income_monthly": 15000,
    "description": "Walk-in registration at reception: Diabetic medicine assistance required.",
    "raw_input": "Walk in case from Korangi"
}
r = requests.post(f"{BASE_URL}{API_PREFIX}/reception/applications", headers=reception_headers, json=walkin_payload)
save_sample("reception_walkin_submit", r.json())

# 13. Volunteer Tasks
r = requests.get(f"{BASE_URL}{API_PREFIX}/volunteer/tasks", headers=volunteer_headers)
save_sample("volunteer_tasks_list", r.json())

# 14. Notifications
r = requests.get(f"{BASE_URL}{API_PREFIX}/notifications", headers=applicant_headers)
save_sample("notifications_list", r.json())

# Device Registration
r = requests.post(f"{BASE_URL}{API_PREFIX}/notifications/devices", headers=applicant_headers, json={"fcm_token": "mock-fcm-token-12345", "platform": "WEB", "device_name": "Chrome Web"})
save_sample("notifications_device_register", r.json())

# 15. 404 Not Found Check
r = requests.get(f"{BASE_URL}{API_PREFIX}/applications/00000000-0000-0000-0000-000000000000", headers=applicant_headers)
save_sample("error_404_not_found", {"status_code": r.status_code, "body": r.json()})

print("API Sampling Completed successfully!")
