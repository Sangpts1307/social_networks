import hmac
import json
import unittest
from hashlib import sha256
from uuid import uuid4
from app.services.document_events import validate_event


class DocumentEventTests(unittest.TestCase):
    def test_signed_document_event_and_tamper_rejection(self):
        key = 'event-signing-key-' + 'x' * 32
        event_id, organization_id, source_id = str(uuid4()), str(uuid4()), str(uuid4())
        event = {'event_id': event_id, 'event_type': 'learning.document.published.v1',
                 'source_service': 'learning', 'payload': {'source_type': 'learning.document',
                 'organization_id': organization_id, 'source_id': source_id, 'document_version_id': str(uuid4())}}
        raw = json.dumps(event).encode()
        signature = hmac.new(key.encode(), raw, sha256).hexdigest()
        self.assertEqual(validate_event(raw, signature, key),
                         (event_id, organization_id, source_id, 'learning.document.published.v1'))
        with self.assertRaises(ValueError):
            validate_event(raw + b' ', signature, key)
        event['source_service'] = 'unknown'
        changed = json.dumps(event).encode()
        with self.assertRaises(ValueError):
            validate_event(changed, hmac.new(key.encode(), changed, sha256).hexdigest(), key)
