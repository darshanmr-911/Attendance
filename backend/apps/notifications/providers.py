import base64
import json
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from django.conf import settings


class SmsProviderError(Exception):
    def __init__(self, message, *, response=None):
        super().__init__(message)
        self.response = response or {}


class TwilioSmsProvider:
    """Send SMS through Twilio's Messages REST endpoint."""

    def send(self, recipient, body):
        sid = settings.TWILIO_ACCOUNT_SID
        token = settings.TWILIO_AUTH_TOKEN
        if not (sid and token and settings.TWILIO_FROM_NUMBER):
            raise SmsProviderError("Twilio is not configured.")

        endpoint = f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Messages.json"
        authorization = base64.b64encode(f"{sid}:{token}".encode()).decode()
        request = Request(
            endpoint,
            data=urlencode(
                {"To": recipient, "From": settings.TWILIO_FROM_NUMBER, "Body": body}
            ).encode(),
            headers={
                "Authorization": f"Basic {authorization}",
                "Content-Type": "application/x-www-form-urlencoded",
                "Accept": "application/json",
            },
            method="POST",
        )
        try:
            with urlopen(request, timeout=settings.SMS_REQUEST_TIMEOUT) as response:
                payload = self._decode_response(response.read())
                status_code = response.status
        except HTTPError as error:
            payload = self._decode_response(error.read())
            raise SmsProviderError(
                payload.get("message", "Twilio rejected the SMS request."),
                response=payload,
            ) from error
        except (URLError, TimeoutError, OSError) as error:
            raise SmsProviderError("Could not reach the SMS provider.") from error

        message_id = payload.get("sid")
        if not 200 <= status_code < 300 or not message_id:
            raise SmsProviderError(
                "The SMS provider did not confirm the message.", response=payload
            )
        return str(message_id), payload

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
