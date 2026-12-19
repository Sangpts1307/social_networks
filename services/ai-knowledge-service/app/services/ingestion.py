"""Reconcile published Learning documents into a source-version graph."""
import base64
from datetime import datetime
from hashlib import sha256
from io import BytesIO
import json
from urllib.request import Request, build_opener
from urllib.parse import urlencode

from neo4j import GraphDatabase
from sqlalchemy import create_engine, text as sql_text
from pypdf import PdfReader
from docx import Document
from openpyxl import load_workbook

from app.core.config import get_settings
from app.services.provider import NoRedirect
from app.services.embedding import embed_many
from app.services.proposals import propose, revoke_source


def learning_internal(path):
    settings = get_settings()
    url = settings.learning_service_url.rstrip('/') + '/api/v1/internal/knowledge/' + path
    with build_opener(NoRedirect).open(Request(url, headers={'x-learning-gateway-key': settings.learning_gateway_key}), timeout=20) as response:
        return json.load(response)['data']


def extract_pages(filename, mime, raw):
    name = filename.lower()
    if name.endswith('.pdf') or mime == 'application/pdf':
        return [(page.extract_text() or '') for page in PdfReader(BytesIO(raw)).pages]
    if name.endswith('.docx') or mime == 'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
        doc = Document(BytesIO(raw))
        paragraphs = [p.text for p in doc.paragraphs if p.text.strip()]
        tables = [' | '.join(str(cell.text) for cell in row.cells) for table in doc.tables for row in table.rows]
        return ['\n'.join(paragraphs + tables)]
    if name.endswith('.xlsx') or mime == 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet':
        book = load_workbook(BytesIO(raw), read_only=True, data_only=True)
        return ['\n'.join(' | '.join(str(cell) for cell in row if cell is not None) for row in sheet.values) for sheet in book.worksheets]
    if name.endswith(('.txt', '.md')) or mime.startswith('text/'):
        return [raw.decode('utf-8-sig')]
    raise ValueError('Unsupported source format: ' + mime)


def chunks(pages, limit=1200, overlap=150):
    for page_number, text in enumerate(pages, 1):
        text = ' '.join(text.split())
        position = 0
        while position < len(text):
            end = min(position + limit, len(text))
            if end < len(text):
                boundary = text.rfind(' ', position + limit // 2, end)
                if boundary > position:
                    end = boundary
            piece = text[position:end].strip()
            if piece:
                yield {'page': page_number, 'offset': position, 'text': piece,
                       'checksum': sha256(piece.encode()).hexdigest()}
            if end == len(text):
                break
            position = max(position + 1, end - overlap)


def sync_document(driver, source):
    """Serialize ingestion of one source across API and worker processes."""
    engine = create_engine(get_settings().database_url, pool_pre_ping=True)
    lock_name = 'knowledge:' + source['source_id']
    try:
        with engine.connect() as connection:
            acquired = connection.execute(sql_text('SELECT GET_LOCK(:name, 30)'), {'name': lock_name}).scalar()
            if acquired != 1:
                raise TimeoutError('Knowledge source is being indexed elsewhere')
            try:
                return _sync_document(driver, source)
            finally:
                connection.execute(sql_text('SELECT RELEASE_LOCK(:name)'), {'name': lock_name})
    finally:
        engine.dispose()


def _sync_document(driver, source):
    org, source_id = source['organization_id'], source['source_id']
    if not source['active']:
        revoke_source(org, source_id)
        driver.execute_query('MATCH ()-[r:CURATED_RELATION {source_id:$id, source_type:"document"}]->() DELETE r', id=source_id)
        driver.execute_query('MATCH (s:KnowledgeSource {organization_id:$org, source_type:"document", source_id:$id}) DETACH DELETE s', org=org, id=source_id)
        return {'source_id': source_id, 'status': 'removed'}
    raw = base64.b64decode(source.pop('file_base64'), validate=True)
    if sha256(raw).hexdigest() != source['sha256']:
        raise ValueError('Source checksum mismatch')
    pieces = list(chunks(extract_pages(source['filename'], source['mime_type'], raw)))
    snapshot = sha256((source['version_id'] + source['sha256'] + source['title'] + (source['summary'] or '')).encode()).hexdigest()
    records, _, _ = driver.execute_query('MATCH (s:KnowledgeSource {organization_id:$org, source_type:"document", source_id:$id}) RETURN s.ingestion_hash AS hash, s.proposal_ready AS proposal_ready', org=org, id=source_id)
    if records and records[0]['hash'] == snapshot:
        if not records[0]['proposal_ready']:
            proposals = propose(source, pieces)
            driver.execute_query('MATCH (s:KnowledgeSource {organization_id:$org, source_type:"document", source_id:$id}) SET s.proposal_ready=$ready', org=org, id=source_id, ready=proposals.get('ready', False))
            return {'source_id': source_id, 'status': 'unchanged', 'chunks': len(pieces), **proposals}
        return {'source_id': source_id, 'status': 'unchanged', 'chunks': len(pieces)}
    driver.execute_query('MATCH ()-[r:CURATED_RELATION {source_id:$id, source_type:"document"}]->() DELETE r', id=source_id)
    driver.execute_query('''
        MERGE (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})
        WITH s OPTIONAL MATCH (s)-[:HAS_CHUNK]->(old:KnowledgeChunk) DETACH DELETE old
    ''', org=org, id=source_id)
    driver.execute_query('MATCH (s:KnowledgeSource {organization_id:$org, source_type:"document", source_id:$id})-[r:HAS_CONCEPT|IN_TOPIC|IN_CATEGORY|CONTRIBUTED_BY|IN_UNIT]->() DELETE r', org=org, id=source_id)
    driver.execute_query('''
        MERGE (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})
        SET s.title=$title, s.summary=$summary, s.version_id=$version, s.ingestion_hash=$hash,
            s.source_hash=$hash,
            s.file_sha256=$file_hash, s.topic_id=$topic, s.category_id=$category,
            s.org_unit_id=$unit, s.owner_user_id=$owner
        MERGE (t:KnowledgeTopic {organization_id:$org, topic_id:$topic})
        MERGE (s)-[:IN_TOPIC]->(t)
    ''', org=org, id=source_id, title=source['title'], summary=source['summary'] or '',
         version=source['version_id'], hash=snapshot, file_hash=source['sha256'],
         topic=source['topic_id'], category=source['category_id'], unit=source['org_unit_id'], owner=source['owner_user_id'])
    if source['category_id']:
        driver.execute_query('''
            MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})
            MERGE (c:KnowledgeCategory {organization_id:$org, category_id:$category})
            MERGE (s)-[:IN_CATEGORY]->(c)
        ''', org=org, id=source_id, category=source['category_id'])
    if source['org_unit_id']:
        driver.execute_query('''
            MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})
            MERGE (u:KnowledgeOrgUnit {organization_id:$org, org_unit_id:$unit})
            MERGE (s)-[:IN_UNIT]->(u)
        ''', org=org, id=source_id, unit=source['org_unit_id'])
    if source['owner_user_id']:
        driver.execute_query('''
            MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})
            MERGE (p:KnowledgePerson {organization_id:$org, user_id:$owner})
            MERGE (s)-[:CONTRIBUTED_BY]->(p)
        ''', org=org, id=source_id, owner=source['owner_user_id'])
    vectors = []
    for start in range(0, len(pieces), 20):
        batch = pieces[start:start + 20]
        try:
            vectors.extend(embed_many(['title: ' + source['title'] + ' | text: ' + piece['text'] for piece in batch]))
        except Exception:
            vectors.extend([None] * len(batch))
    for index, piece in enumerate(pieces):
        vector = vectors[index]
        driver.execute_query('''
            MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})
            CREATE (s)-[:HAS_CHUNK]->(:KnowledgeChunk {organization_id:$org, source_id:$id,
              version_id:$version, ordinal:$ordinal, page:$page, offset:$offset, text:$text, checksum:$checksum, embedding:$embedding})
        ''', org=org, id=source_id, version=source['version_id'], ordinal=index, embedding=vector, **piece)
    proposals = propose(source, pieces)
    driver.execute_query('MATCH (s:KnowledgeSource {organization_id:$org, source_type:"document", source_id:$id}) SET s.proposal_ready=$ready', org=org, id=source_id, ready=proposals.get('ready', False))
    return {'source_id': source_id, 'status': 'indexed', 'chunks': len(pieces), **proposals}


def reconcile():
    settings = get_settings()
    with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
        driver.execute_query("CREATE VECTOR INDEX knowledge_chunk_embedding IF NOT EXISTS FOR (c:KnowledgeChunk) ON (c.embedding) OPTIONS {indexConfig: {`vector.dimensions`: 768, `vector.similarity_function`: 'cosine'}}")
        driver.execute_query('CREATE FULLTEXT INDEX knowledge_chunk_text IF NOT EXISTS FOR (c:KnowledgeChunk) ON EACH [c.text]')
        rows, _, _ = driver.execute_query('MERGE (c:KnowledgeIngestionCursor {name:"learning-documents"}) ON CREATE SET c.after="1970-01-01 00:00:00", c.after_id="00000000-0000-0000-0000-000000000000" RETURN c.after AS after, c.after_id AS after_id')
        after, after_id = rows[0]['after'], rows[0]['after_id']
        changes = learning_internal('changes?' + urlencode({'after': after, 'after_id': after_id}))
        result = []
        for change in changes:
            source = learning_internal('sources/' + change['organization_id'] + '/' + change['id'])
            source.update(organization_id=change['organization_id'], source_id=change['id'])
            result.append(sync_document(driver, source))
            after, after_id = str(change['updated_at'])[:19], change['id']
            driver.execute_query('MATCH (c:KnowledgeIngestionCursor {name:"learning-documents"}) SET c.after=$after, c.after_id=$after_id', after=after, after_id=after_id)
        pending, _, _ = driver.execute_query('''
            MATCH (s:KnowledgeSource {source_type:'document'})
            WHERE s.proposal_ready = false
            RETURN s.organization_id AS org, s.source_id AS id LIMIT 10
        ''')
        for row in pending:
            source = learning_internal('sources/' + row['org'] + '/' + row['id'])
            source.update(organization_id=row['org'], source_id=row['id'])
            result.append(sync_document(driver, source))
        try:
            backfill_embeddings(driver, 20)
        except Exception:
            pass
        return result


def backfill_embeddings(driver, limit=50):
    missing, _, _ = driver.execute_query('''
        MATCH (s:KnowledgeSource)-[:HAS_CHUNK]->(c:KnowledgeChunk)
        WHERE c.embedding IS NULL
        RETURN elementId(c) AS id, s.title AS title, c.text AS text LIMIT $limit
    ''', limit=limit)
    if not missing:
        return 0
    vectors = embed_many(['title: ' + row['title'] + ' | text: ' + row['text'] for row in missing])
    for row, vector in zip(missing, vectors):
        if vector:
            driver.execute_query('MATCH (c:KnowledgeChunk) WHERE elementId(c)=$id SET c.embedding=$vector', id=row['id'], vector=vector)
    return len(missing)
