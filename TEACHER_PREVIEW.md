# AttendAlert teacher preview

Install the signed **AttendAlert Preview** APK from the [prerelease](https://github.com/darshanmr-911/Attendance/releases/tag/preview-v1.1.0-rc.2). It has its own Android application ID and secure storage. Keep the stable installation if needed. Both apps use the **live database**. Use the verification class for demonstrations.

## Enroll one phone

1. An administrator opens [Teacher profiles](https://attendalert-api-t18z.onrender.com/admin/people/teacherprofile/) in a trusted browser and signs in with the existing Django administrator account.
2. Confirm that the non-admin teacher is active and assigned to the appropriate class and subject. Select that teacher only, choose **Issue one-time device code**, and select **Go**.
3. Enter the code directly in **AttendAlert Preview** on the authorized phone within ten minutes. Do not send codes through GitHub or chat. Close the administrator page.
4. On later launches the dashboard opens directly. Keep Android screen lock enabled. The device credential is a bearer token in secure storage. A device with a compromised operating system needs revocation.

For a lost or retired phone, select its row in [Teacher devices](https://attendalert-api-t18z.onrender.com/admin/authentication/teacherdevice/) and choose **Revoke selected devices or unused codes**. The server rejects the next authenticated request. Removing a device in the app while offline also requires server-side revocation by the administrator. Reinstalling or clearing app data requires a new code.

## Classroom workflow

Use **View students** to search by name, USN or roll number. Choose the class and semester together. Enter each guardian's distinct international number. Confirmed removal deactivates the student and preserves attendance history.

Select a class and subject assignment, date and period. With no search filter, **Mark All Present** covers the whole roster. With a filter, the bulk controls affect visible students only. Review the unmarked count before saving. Existing records are corrected separately. Corrections do not trigger another attendance SMS for the same student, guardian, subject, date and period.

## Before enabling messages

SMS is off. Do not use demo contact data for delivery. Confirm the school's authorization and each guardian's explicit opt-in, disclosure and opt-out process. Record consent for each student and E.164 phone in [Guardian SMS consents](https://attendalert-api-t18z.onrender.com/admin/notifications/guardiansmsconsent/) with a verifiable evidence reference. Revoke consent immediately on withdrawal. Recording a number alone does not authorize SMS.

Confirm the sender route, destination permissions, approved template and applicable charges with Twilio before enabling SMS_ATTENDANCE_NOTIFICATIONS_ENABLED on Render. Keep credentials in Render only. Leave legacy absence notifications off. The [Twilio India guidelines](https://www.twilio.com/en-us/guidelines/in/sms) distinguish international routing from domestic DLT registration. Check [TRAI requirements](https://trai.gov.in/manage-your-consent) and the [Twilio Messaging Policy](https://www.twilio.com/en-us/legal/messaging-policy), including initial opt-out wording. Do not activate the requested text until the sender and opt-out process are compliant.

The requested em dash can cause Unicode segmentation. [India pricing](https://www.twilio.com/en-us/sms/pricing/in) is per segment, per recipient. Confirm billing and [segment length](https://www.twilio.com/docs/glossary/what-sms-character-limit) with real template lengths. A provider acceptance is not proof of delivery. Use **Parent SMS history** to refresh delivery and retry confirmed failures. Reconcile unknown or interrupted submissions in Twilio before any manual action.

## Verification and release

Run Django tests with a disposable database and mock SMS, then Flutter analysis and tests. Branch CI runs isolated PostgreSQL migration and API tests. The release tag must match the preview version and belong to this branch. The preview workflow verifies the production enrollment endpoint with an empty payload, APK identity, signature, Android 15 installation, enrollment screen and uploaded bytes. It publishes only a prerelease with latest disabled. Never merge this preview workflow or package suffix into the stable release path without review.
