import base64
import json
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen

from django.conf import settings


class SmsProviderError(Exception):
    def __init__(self, message, *, response=None, uncertain=False):
        super().__init__(message)
        self.response = response or {}
        self.uncertain = uncertain


class TwilioSmsProvider:
    """Send SMS and query delivery status through Twilio's Messages REST API."""

    def _credentials(self):
        sid = settings.TWILIO_ACCOUNT_SID
        token = settings.TWILIO_AUTH_TOKEN
        if not (sid and token and settings.TWILIO_FROM_NUMBER):
            raise SmsProviderError("Twilio is not configured.")
        authorization = base64.b64encode(f"{sid}:{token}".encode()).decode()
        return sid, authorization

    def send(self, recipient, body):
        sid, authorization = self._credentials()
        endpoint = f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Messages.json"
        form_data = {
            "To": recipient,
            "From": settings.TWILIO_FROM_NUMBER,
            "Body": body,
        }
        callback_url = getattr(settings, "TWILIO_STATUS_CALLBACK_URL", "")
        if callback_url:
            form_data["StatusCallback"] = callback_url

        request = Request(
            endpoint,
            data=urlencode(form_data).encode(),
            headers={
                "Authorization": f"Basic {authorization}",
                "Content-Type": "application/x-www-form-urlencoded",
                "Accept": "application/json",
            },
            method="POST",
        )
        status_code, payload = self._execute(request)
        message_id = payload.get("sid")
        if not 200 <= status_code < 300 or not message_id:
            raise SmsProviderError(
                "The SMS provider did not confirm the message.", response=payload, uncertain=True
            )
        return str(message_id), payload

    def fetch_status(self, message_id):
        if not message_id or not str(message_id).strip():
            raise SmsProviderError("A provider message ID is required.")
        sid, authorization = self._credentials()
        safe_message_id = quote(str(message_id).strip(), safe="")
        endpoint = (
            f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Messages/"
            f"{safe_message_id}.json"
        )
        request = Request(
            endpoint,
            headers={
                "Authorization": f"Basic {authorization}",
                "Accept": "application/json",
            },
            method="GET",
        )
        status_code, payload = self._execute(request)
        if not 200 <= status_code < 300 or not payload.get("sid"):
            raise SmsProviderError(
                "The SMS provider did not return valid message status.",
                response=payload,
            )
        return payload

    def _execute(self, request):
        try:
            with urlopen(request, timeout=settings.SMS_REQUEST_TIMEOUT) as response:
                payload = self._decode_response(response.read())
                status_code = response.status
        except HTTPError as error:
            payload = self._decode_response(error.read())
            raise SmsProviderError(
                payload.get("message", "Twilio rejected the SMS request."),
                response=payload, uncertain=error.code >= 500,
            ) from error
        except (URLError, TimeoutError, OSError) as error:
            raise SmsProviderError("Could not reach the SMS provider.", uncertain=True) from error
        return status_code, payload

    @staticmethod
    def _decode_response(raw):
        try:
            payload = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise SmsProviderError("The SMS provider returned an invalid response.")
        if not isinstance(payload, dict):
            raise SmsProviderError("The SMS provider returned an invalid response.")
        return payload


def get_sms_provider():
    if settings.SMS_PROVIDER == "twilio":
        return TwilioSmsProvider()
    raise SmsProviderError("The configured SMS provider is not supported.")
