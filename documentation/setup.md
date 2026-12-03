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

For a local login account, create a superuser interactively with
`python manage.py createsuperuser`, or use the user-management instructions in
[api.md](./api.md) for a regular development user.

HOD accounts must be associated with exactly one department before they can use
the API. In Django admin, create or edit a user, set its role to `hod`, and set
its department. Existing HOD accounts without a department are denied protected
API access until an administrator assigns one. Department creation is reserved
for platform administrators; the HOD can view and edit their assigned department.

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

SMS is disabled by default. To enable absence alerts, shortage alerts, or both,
configure Twilio credentials in the deployment environment (or local `.env`):

```dotenv
SMS_PROVIDER=twilio
SMS_ABSENCE_NOTIFICATIONS_ENABLED=true
SMS_SHORTAGE_NOTIFICATIONS_ENABLED=true
TWILIO_ACCOUNT_SID=your-account-sid
TWILIO_AUTH_TOKEN=your-auth-token
TWILIO_FROM_NUMBER=+15550001111
```

Keep credentials out of version control. Parent phone numbers must use E.164
format (for example `+919876543210`). Attendance absences are notified when
records are created or changed to absent, including batch entry. Shortage alerts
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

For an Android emulator, choose its device ID from `flutter devices` and run
`flutter run -d <android-emulator-id>`. The app uses
`http://10.0.2.2:8000/api/v1` by default on Android emulators; debug builds allow
local cleartext HTTP. macOS defaults to `http://127.0.0.1:8000/api/v1` and its
debug/release entitlements permit outbound API requests.

If Flutter selects a newer incompatible JDK, point it to JDK 17 before building (the path below matches the current macOS development environment):

```bash
export JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
```

The app defaults to `http://10.0.2.2:8000/api/v1` on Android emulators and `http://127.0.0.1:8000/api/v1` on iOS simulators. On an iOS simulator run:

```bash
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
```

For a physical Android or iOS device, bind Django to `0.0.0.0:8000`, add the
development machine's LAN IP to `DJANGO_ALLOWED_HOSTS`, and set the API URL to
`http://<LAN_IP>:8000/api/v1`. For example, replace `<LAN_IP>` below with the
Mac's actual address:

```bash
# Backend terminal, from backend/
DJANGO_ALLOWED_HOSTS=localhost,127.0.0.1,<LAN_IP> python manage.py runserver 0.0.0.0:8000

# Flutter terminal, from mobile_app/
flutter run -d <android-device-id> --dart-define=API_BASE_URL=http://<LAN_IP>:8000/api/v1
```

The phone and development machine must be on the same reachable network. Use
HTTPS for deployed environments.

Android release builds require a private upload keystore. Copy `mobile_app/android/key.properties.example` to `mobile_app/android/key.properties`, replace every example value with the locally generated keystore details, and keep both the properties file and keystore out of version control. Debug builds do not need a keystore file.

## Checks

```bash
# From backend/, with the virtual environment active
python manage.py test

# From mobile_app/
flutter analyze
flutter test
```
