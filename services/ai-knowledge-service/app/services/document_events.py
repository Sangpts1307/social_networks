"""Consume signed Learning document events; reconciliation remains a safety net."""
import hmac
import json
from hashlib import sha256
from urllib.request import Request, build_opener
from uuid import UUID

import pika
from neo4j import GraphDatabase
from sqlalchemy import create_engine, text

from app.core.config import get_settings
from app.services.ingestion import learning_internal, sync_document
from app.services.provider import NoRedirect


def publish_outbox():
    settings = get_settings()
    request = Request(settings.learning_service_url.rstrip('/') + '/api/v1/internal/knowledge/events/publish',
                      data=b'{}', method='POST', headers={'x-learning-gateway-key': settings.learning_gateway_key,
                                                        'Content-Type': 'application/json'})
    with build_opener(NoRedirect).open(request, timeout=30) as response:
        return json.load(response)['data']['published']


def validate_event(raw: bytes, signature: str, signing_key: str):
    if len(signing_key) < 32 or not hmac.compare_digest(hmac.new(signing_key.encode(), raw, sha256).hexdigest(), signature):
        raise ValueError('Invalid event signature')
    event = json.loads(raw)
    if event.get('source_service') != 'learning' or not event.get('event_type', '').startswith('learning.document.'):
        raise ValueError('Unexpected event producer or type')
    payload = event.get('payload') or {}
    if payload.get('source_type') != 'learning.document':
        raise ValueError('Unexpected source type')
    event_id = str(UUID(event['event_id']))
    org = str(UUID(payload['organization_id']))
    source_id = str(UUID(payload['source_id']))
    return event_id, org, source_id, event['event_type']


def consume_events(limit=100):
    settings = get_settings()
    if not all((settings.rabbitmq_user, settings.rabbitmq_password, settings.learning_event_signing_key)):
        return 0
    parameters = pika.ConnectionParameters(host=settings.rabbitmq_host, port=settings.rabbitmq_port,
        virtual_host=settings.rabbitmq_vhost,
        credentials=pika.PlainCredentials(settings.rabbitmq_user, settings.rabbitmq_password),
        connection_attempts=1, socket_timeout=5, blocked_connection_timeout=10, heartbeat=30)
    connection = pika.BlockingConnection(parameters)
    count = 0
    try:
        channel = connection.channel()
        exchange = settings.rabbitmq_exchange
        queue = settings.rabbitmq_knowledge_queue
        channel.exchange_declare(exchange=exchange, exchange_type='topic', durable=True)
        channel.exchange_declare(exchange=exchange + '.dead', exchange_type='fanout', durable=True)
        channel.queue_declare(queue=queue + '.dead', durable=True)
        channel.queue_bind(queue=queue + '.dead', exchange=exchange + '.dead')
        channel.queue_declare(queue=queue, durable=True,
            arguments={'x-dead-letter-exchange': exchange + '.dead'})
        channel.queue_bind(queue=queue, exchange=exchange, routing_key='learning.document.#')
        engine = create_engine(settings.database_url, pool_pre_ping=True)
        try:
            with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
                for _ in range(limit):
                    method, properties, body = channel.basic_get(queue=queue, auto_ack=False)
                    if method is None:
                        break
                    try:
                        event_id, org, source_id, event_type = validate_event(
                            body, str((properties.headers or {}).get('signature', '')), settings.learning_event_signing_key)
                    except (ValueError, KeyError, TypeError, json.JSONDecodeError):
                        channel.basic_reject(method.delivery_tag, requeue=False)
                        continue
                    try:
                        with engine.connect() as db:
                            seen = db.execute(text('SELECT 1 FROM processed_knowledge_events WHERE id=:id'), {'id': event_id}).first()
                        if not seen:
                            source = learning_internal('sources/' + org + '/' + source_id)
                            source.update(organization_id=org, source_id=source_id)
                            sync_document(driver, source)
                            with engine.begin() as db:
                                db.execute(text('INSERT IGNORE INTO processed_knowledge_events (id, source_id, event_type, processed_at) VALUES (:id,:source_id,:event_type,NOW())'),
                                    {'id': event_id, 'source_id': source_id, 'event_type': event_type})
                        channel.basic_ack(method.delivery_tag)
                        count += 1
                    except Exception:
                        channel.basic_nack(method.delivery_tag, requeue=True)
                        break
        finally:
            engine.dispose()
        return count
    finally:
        connection.close()
