"""Fill missing Gemini vectors in bounded batches; safe to restart."""
import time
from neo4j import GraphDatabase
from app.core.config import get_settings
from app.services.ingestion import backfill_embeddings


def run(batch_size=50, max_batches=100):
    settings = get_settings()
    completed = 0
    consecutive_failures = 0
    with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
        for _ in range(max_batches):
            try:
                count = backfill_embeddings(driver, batch_size)
                completed += count
                consecutive_failures = 0
                print(f'backfilled={completed} latest_batch={count}', flush=True)
                if count == 0:
                    break
            except Exception as error:
                consecutive_failures += 1
                print(f'provider_retry={type(error).__name__}', flush=True)
                if consecutive_failures >= 4:
                    break
                time.sleep(min(60, 10 * consecutive_failures))
    return completed


if __name__ == '__main__':
    run()
