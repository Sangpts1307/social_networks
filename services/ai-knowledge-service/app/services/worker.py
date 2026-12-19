"""Single process reconciliation loop; errors are logged and retried."""
import asyncio
import logging
from app.services.ingestion import reconcile
from app.services.document_events import consume_events, publish_outbox

log = logging.getLogger(__name__)


async def run_forever(interval_seconds=60):
    while True:
        try:
            await asyncio.to_thread(consume_events, 0)
            published = await asyncio.to_thread(publish_outbox)
            consumed = await asyncio.to_thread(consume_events)
            if published or consumed:
                log.info('Knowledge events: published=%d consumed=%d', published, consumed)
        except asyncio.CancelledError:
            raise
        except Exception:
            log.exception('Knowledge event delivery failed; reconciliation will continue')
        try:
            rows = await asyncio.to_thread(reconcile)
            if rows:
                log.info('Knowledge reconciliation processed %d sources', len(rows))
        except asyncio.CancelledError:
            raise
        except Exception:
            log.exception('Knowledge reconciliation failed; will retry')
        await asyncio.sleep(interval_seconds)
