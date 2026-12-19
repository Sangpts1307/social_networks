# AI Knowledge Service

Learning owns documents and access rules. The AI service reads only published, clean document versions through Learning's authenticated internal endpoint. Learning publishes signed document lifecycle events through RabbitMQ; the AI worker consumes a durable queue and records processed event IDs. A 60-second reconciliation loop repairs missed events and retries unavailable providers. The worker extracts PDF/DOCX/XLSX text, creates page/offset/checksum chunks, and projects source, topic, category, owner and chunks into Neo4j. Reprocessing the same file version is idempotent. Archive, delete and version changes remove outdated source links; every search and graph response checks Learning authorization again.

Gemini embeddings support semantic ranking; keyword ranking continues when embedding quota or the API is unavailable. `/api/v1/ai/status` reports `sources`, `chunks`, `embedded_chunks` and `hybrid_search_ready`. The worker retries missing vectors in batches of 20. OpenAI, Gemini and Groq can generate structured concept and relation proposals; provider order is set by `AI_PROVIDER_ORDER`. Proposals require a human reviewer. The Admin **Curation tri thức AI** page approves and syncs concepts and relations to Neo4j. Approved concepts are canonical per organization so related documents can be found through a shared concept. The Admin graph page and Learning web screen read the actual graph and search APIs.

## Setup

1. Configure `.env` using `.env.example`. `LEARNING_GATEWAY_KEY` must match Learning's gateway key. Configure the Learning service URL, MySQL, Neo4j and at least one generation provider. Gemini is required for vector search.
2. Configure the same `LEARNING_EVENT_SIGNING_KEY` in Learning and AI, and set `RABBITMQ_*` in both services. Install `requirements.txt` and run `python -m alembic upgrade head` in this directory.
3. Start RabbitMQ, Learning and AI services. `uvicorn app.main:app --host 0.0.0.0 --port 8090` starts the event consumer and reconciliation worker with the API. Run one API worker process; source ingestion is serialized with a MySQL advisory lock.
4. For graph data created before stable file-version hashes were introduced, run `PYTHONPATH=. python scripts/repair_curated_graph_hashes.py` once. It verifies the current Learning version and checksum before updating approved provenance and removes graph edges that lack an approved proposal.
5. Check `/api/v1/ai/status` through Gateway and wait for `embedded_chunks` to catch up to `chunks`. Keyword search is available throughout backfill.
6. To accelerate vector backfill, run `PYTHONPATH=. python scripts/backfill_embeddings.py`. Gemini quota errors are retried; the regular worker also fills missing vectors. Run `PYTHONPATH=. python evaluation/evaluate.py` to score Vietnamese HR search cases. Gold cases are in `evaluation/vi_hr_queries.json` and should be reviewed when demo content changes.

## API paths through Gateway

- `GET /api/v1/ai/search?q=...`: keyword, semantic and graph search with authorized document citations.
- `GET /api/v1/ai/curation/sources/{type}/{id}/graph` and `/related`: source graph and related authorized sources.
- `GET /api/v1/ai/curation/pending` and `/relations/pending`: reviewer queues.
- `POST /api/v1/ai/curation/concepts/{id}/review` and `/sync`; equivalent relation paths: review and publish approved nodes/edges.

- `GET /api/v1/ai/curation/concepts/approved?q=...` and `POST /api/v1/ai/curation/concepts/{id}/merge`: find and merge duplicate approved concepts within one organization, preserving aliases for later sync.

Question/answer creation remains in Learning. Q&A indexing into the AI graph and scanned PDF OCR are not in this ingestion worker. Free tier embedding limits can delay vector coverage; the status endpoint shows the backlog.
