# Teacher account preview

This APK uses the stable application ID and release certificate. Use a test device since installing it may upgrade an existing installation. The preview points at the shared AttendAlert API. Existing login works independently of the public signup switch. Until the server update and sender verification, account emails are unavailable.

## Isolated acceptance checks

Use a disposable PostgreSQL instance and a separate Django environment with no production secrets. CI migrates its own database, checks readiness and runs the API tests. Run `python manage.py test apps.authentication.test_public_accounts` for the signup, reset, workspace and delivery cases. These tests use in-memory mail and mock the Resend and SMS transports. Keep local single-teacher mode disabled. Never point staging at the shared database.

1. Register two different addresses with the same institution. Follow each email link in a browser and confirm the registration password. Sign in on the app.
2. Each account already has a department. Start at **Class setup → Academic year and semester**, then add a class and subject and link the subject to the class. Add a student with guardians. Duplicate USNs across these two accounts are allowed.
3. Submit attendance and verify the second account cannot view or change the first account's students, records, reports or SMS history.
4. Use **Forgot Password**. Set a new password through the email link. Confirm that a reused link and old credentials fail and the new password works.

## Shared Render rollout requires approval

Keep the Blueprint on main. Before deploying an approved revision, back up PostgreSQL and review `python manage.py migrate --plan`. Existing students and years retain a null workspace. Never roll back the uniqueness migrations after different teachers have created matching identifiers without reconciling those records.

Keep `PUBLIC_REGISTRATION_ENABLED=false`. Configure `RESEND_API_KEY` and `EMAIL_FROM` privately on the Render web service after verifying the sender domain in Resend. Use a sending-only key for the domain. Disable email link tracking. The HTTPS account origin defaults to the Render external hostname. For a custom host set `ACCOUNT_ORIGIN` to its HTTPS origin without a path and add its hostname to the allowed hosts. Test delivery to an authorized inbox before enabling registration. Inspect the Resend account's plan limits before enabling email. Signup and recovery share an application limit of 90 delivery requests per 24 hours and three per address per hour. Links expire after 20 minutes.

Leave SMS disabled until sender, consent and spending approval are in place. Only enable attendance notifications. A verified workspace starts at zero attempts per day. An administrator must set the daily allowance in Teacher workspaces and record independent consent evidence for each student and guardian number. The server caps attempts at 50 per workspace per local day, counting retries. This counts provider requests, not billable message segments. Legacy accounts without verified workspaces cannot send under the production gate.
