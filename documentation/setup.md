# Development setup

## Prerequisites

- Python 3.11 or newer (use a Django-supported version for your deployment)
- PostgreSQL 14 or newer for PostgreSQL development/production
- Flutter stable and Dart (see the Flutter installation guide for Android/iOS tooling)
- JDK 17 for Android builds with the generated Gradle configuration

## Backend

From the project root:

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
cp .env.example .env
```

The example environment uses SQLite by default, so the first run works without PostgreSQL. To use PostgreSQL, create a database and role, then set `DB_ENGINE=postgresql`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_HOST`, and `DB_PORT` in `backend/.env`. Example local SQL (run as a PostgreSQL administrator):

```sql
CREATE ROLE attendalert_user LOGIN PASSWORD 'replace-with-a-local-secret';
CREATE DATABASE attendalert OWNER attendalert_user;
```

Replace the example secret locally; do not commit `.env`. Create tables and start the API:

```bash
python manage.py migrate
python manage.py runserver 127.0.0.1:8000
```

The API is available at `http://127.0.0.1:8000/api/v1/`. Swagger UI is at `/api/v1/docs/`. To use production settings, set `DJANGO_SETTINGS_MODULE=config.settings.production` and supply a strong `DJANGO_SECRET_KEY`, all PostgreSQL connection variables, `DJANGO_ALLOWED_HOSTS`, and any required origin lists. Production settings reject SQLite and a default/empty secret.

If no active class exists, choose **Set up classes** from Add Student or the
empty dashboard. Create or select a department, add the academic year and
semester, then create an active class and section. These setup writes are
available only through the loopback-only local API. Attendance still requires
an existing class-subject offering; the app reads those offerings and preserves
them as the links used by attendance records.

### Private local access

Development settings enable `LOCAL_SINGLE_TEACHER_MODE` by default. It creates
an in-memory teacher identity only for API requests whose client address is
loopback and whose host is `localhost`, `127.0.0.1`, or `::1`. It is also
disabled whenever `DJANGO_DEBUG` is false. Student and guardian APIs therefore
remain unavailable to other devices on the LAN, even if the development server
is accidentally bound beyond loopback.

Run the backend bound to loopback only:

```bash
python manage.py runserver 127.0.0.1:8000
```

Do not bind this local, no-login configuration to `0.0.0.0` or a LAN address.
For USB-connected Android development, enable USB debugging and forward the
backend port with Android Debug Bridge:

```bash
adb reverse tcp:8000 tcp:8000
```

Then launch the app using the forwarded loopback URL:

```bash
cd ../mobile_app
flutter run -d <android-device-id> --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
```

The same loopback URL is used by macOS and iOS simulators. Android devices
without USB reverse forwarding and physical iOS devices are not supported by
this no-login mode.

### Production deployment checks

Use `config.settings.production` behind a trusted HTTPS reverse proxy and run
the following checks as part of release preparation:

```bash
DJANGO_SETTINGS_MODULE=config.settings.production python manage.py check --deploy
DJANGO_SETTINGS_MODULE=config.settings.production python manage.py makemigrations --check --dry-run
DJANGO_SETTINGS_MODULE=config.settings.production python manage.py collectstatic --noinput
DJANGO_SETTINGS_MODULE=config.settings.production python manage.py migrate
```

Supply a unique random `DJANGO_SECRET_KEY`, PostgreSQL credentials, exact
`DJANGO_ALLOWED_HOSTS`, and HTTPS-only `CORS_ALLOWED_ORIGINS` and
`CSRF_TRUSTED_ORIGINS`. `SECURE_PROXY_SSL_HEADER` trusts
`X-Forwarded-Proto`; configure the reverse proxy to remove any client-supplied
value and set the header itself. Do not expose Django directly to untrusted
networks. Start the WSGI application with Gunicorn from `backend/`:

```bash
DJANGO_SETTINGS_MODULE=config.settings.production gunicorn config.wsgi:application --bind 0.0.0.0:${PORT:-8000} --workers ${WEB_CONCURRENCY:-3}
```

Production middleware uses WhiteNoise with compressed, manifest-named static
assets for Django admin. Run `collectstatic` during release preparation, before
starting application workers. User-uploaded media is not currently part of the
application; if added, store it in a durable private object store rather than
WhiteNoise or an ephemeral application filesystem.

HSTS is enabled for the production host with a one-year max age. HSTS coverage
for subdomains and browser preload are opt-in through
`SECURE_HSTS_INCLUDE_SUBDOMAINS=true` and `SECURE_HSTS_PRELOAD=true`. Enable
either only after every affected hostname supports HTTPS and the domain owner
has reviewed the long-lived browser behavior. Keep SMS disabled until provider
credentials and notification policy have been verified in the target environment.

### Parent SMS notifications

SMS is disabled by default. To enable attendance alerts and/or shortage alerts,
configure Twilio credentials in the deployment environment (or local `.env`):

```dotenv
SMS_PROVIDER=twilio
SMS_ATTENDANCE_NOTIFICATIONS_ENABLED=true
SMS_SHORTAGE_NOTIFICATIONS_ENABLED=true
TWILIO_ACCOUNT_SID=your-account-sid
TWILIO_AUTH_TOKEN=your-auth-token
TWILIO_FROM_NUMBER=+15550001111
```

Keep credentials out of version control. Parent and additional guardian phone numbers must use E.164 format (for example
`+919876543210`). Attendance submission alerts include the student, subject,
date, and status and are sent to both distinct guardian numbers. Duplicate
attempts for the same attendance submission and recipient are suppressed.
Shortage alerts
are calculated for the current semester and sent once per student, subject
assignment, and semester when their percentage is below
`ATTENDANCE_SHORTAGE_THRESHOLD`.

Schedule `python manage.py send_attendance_shortage_notifications` daily, and
schedule `python manage.py retry_sms_notifications` at an interval matching
`SMS_RETRY_INTERVAL_SECONDS` (five minutes by default). Delivery history is
available at `/api/v1/notifications/sms/`. A `sent` status means Twilio accepted
the request and returned a message ID; it does not confirm handset delivery.
Provider credentials are required at startup whenever either alert type is
enabled. Tests mock the provider and never send real SMS messages.

For a Linux host using cron, these example entries run retries every five
minutes and the shortage scan once a day. Replace the paths and ensure the cron
process receives the same production environment securely as the web workers;
do not put credentials directly in the crontab. Times use the host's scheduler
timezone.

```cron
*/5 * * * * cd /srv/attendalert/backend && DJANGO_SETTINGS_MODULE=config.settings.production /srv/attendalert/backend/.venv/bin/python manage.py retry_sms_notifications
15 2 * * * cd /srv/attendalert/backend && DJANGO_SETTINGS_MODULE=config.settings.production /srv/attendalert/backend/.venv/bin/python manage.py send_attendance_shortage_notifications
```

## Flutter

In another terminal:

```bash
cd mobile_app
flutter pub get
flutter devices
flutter run -d macos
```

Flutter defaults to `http://127.0.0.1:8000/api/v1`. For an Android device,
connect over USB, enable USB debugging, and use the `adb reverse` and
`--dart-define` commands above. Debug builds allow local cleartext HTTP.

If Flutter selects a newer incompatible JDK, point it to JDK 17 before building:

```bash
export JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
```

The mobile app deliberately has no account sign-in and must not be pointed at
a remote or cloud API. Before any remote deployment, stop and design a real
authentication and authorization flow for the mobile client, keep student and
guardian APIs protected, and use HTTPS. Do not make the API public as a shortcut.

Android release builds require a private upload keystore. Copy `mobile_app/android/key.properties.example` to `mobile_app/android/key.properties`, replace every example value with the locally generated keystore details, and keep both the properties file and keystore out of version control. Debug builds do not need a keystore file.

## Checks

```bash
# From backend/, with the virtual environment active
python manage.py test

# From mobile_app/
flutter analyze
flutter test
```
