"""Combine lexical and semantic chunk scores, then recheck Learning ACL."""
import re
import json
import math
from uuid import UUID
from neo4j import GraphDatabase
from app.core.config import get_settings
from app.services.embedding import embed
from app.services.provider import generate_suggestion


def analyze_query(query):
    if len(query.split()) < 4:
        return {'keywords': [], 'concepts': []}
    try:
        raw = generate_suggestion(query, 'query_json').strip()
        if raw.startswith('```'):
            raw = raw.split('\n', 1)[1].rsplit('```', 1)[0]
        data = json.loads(raw)
        return {key: [v.strip()[:80] for v in data.get(key, [])[:5] if isinstance(v, str) and v.strip()]
                for key in ('keywords', 'concepts')}
    except Exception:
        return {'keywords': [], 'concepts': []}


def retrieve(query, identity, request, analysis=None):
    settings = get_settings()
    expanded = ' '.join((analysis or {}).get('keywords', []) + (analysis or {}).get('concepts', []))
    tokens = list(dict.fromkeys(token.lower() for token in re.findall(r'\w+', query + ' ' + expanded, re.UNICODE) if len(token) > 2))
    try:
        vector = embed('task: search result | query: ' + query, query=True)
    except Exception:
        vector = None
    with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
        records, _, _ = driver.execute_query('''
            MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document'})-[:HAS_CHUNK]->(c:KnowledgeChunk)
            RETURN s.source_id AS id, s.version_id AS version, s.title AS title,
                   c.text AS text, c.page AS page, c.offset AS offset, c.embedding AS embedding
        ''', org=identity['organization'])
    scored = {}
    for row in records:
        if not row.get('title') or not row.get('text') or not row.get('id'):
            continue
        content = (row['title'] + ' ' + row['text']).lower()
        lexical = sum(1 for token in tokens if token in content) / max(len(tokens), 1)
        candidate = row['embedding']
        semantic = 0
        if vector and candidate and len(vector) == len(candidate):
            denominator = math.sqrt(sum(a*a for a in vector) * sum(b*b for b in candidate))
            semantic = sum(a*b for a, b in zip(vector, candidate)) / denominator if denominator else 0
        score = lexical * .55 + max(0, semantic) * .45
        if score <= 0:
            continue
        item = {'source_type': 'document', 'source_id': row['id'], 'title': row['title'],
                'version_id': row['version'], 'score': round(score, 4),
                'citation': {'page': row['page'], 'offset': row['offset'], 'excerpt': row['text'][:240]}}
        if row['id'] not in scored or scored[row['id']]['score'] < score:
            scored[row['id']] = item
    from app.api.routes.assistant import learning_get
    visible = []
    for item in sorted(scored.values(), key=lambda x: x['score'], reverse=True)[:50]:
        try:
            source = learning_get('/knowledge-items/' + str(UUID(item['source_id'])), identity, request)['data']
        except Exception:
            continue
        if source.get('published_version_id') != item['version_id']:
            continue
        visible.append(item)
        if len(visible) >= 20:
            break
    return visible, 'hybrid' if vector else 'lexical'
