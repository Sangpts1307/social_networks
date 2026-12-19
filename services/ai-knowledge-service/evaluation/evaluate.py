"""Run permission-aware Vietnamese retrieval/graph evaluation on demo HR docs."""
import json
import os
import re
import unicodedata
from pathlib import Path
from types import SimpleNamespace
from uuid import UUID, uuid4

from app.api.routes.assistant import search, learning_get
from app.api.routes.curation import source_graph, related_sources


def normalized(value):
    text = unicodedata.normalize('NFD', value.casefold())
    return re.sub(r'\s+', ' ', ''.join(ch for ch in text if unicodedata.category(ch) != 'Mn')).strip()


def actor(org, user):
    return {'organization': org, 'user': user,
            'context': {'version': 1, 'org_unit_ids': [], 'grants': [
                {'role_id': user, 'scope_type': 'organization', 'permissions': ['learning.documents.read']}]}}


def evaluate():
    org = os.environ.get('EVAL_ORGANIZATION_ID', '10000000-0000-4000-8000-000000000001')
    user = os.environ.get('EVAL_USER_ID', '30000000-0000-4000-8000-000000000001')
    identity = actor(org, user)
    request = SimpleNamespace(headers={'x-authenticated-permissions': 'learning.documents.read'})
    documents = learning_get('/knowledge-items', identity, request)['data']
    by_code = {document['title'].split(' · ', 1)[0]: document for document in documents if ' · ' in document['title']}
    cases = json.loads((Path(__file__).parent / 'vi_hr_queries.json').read_text())['cases']
    findings = []
    for case in cases:
        response = search(request, case['query'], identity)['data']
        ranked = response['ranked_sources']
        candidates = list(dict.fromkeys([item['source_id'] for item in ranked] + [item['id'] for item in response['documents']]))
        expected = [by_code[code] for code in case['expected_doc_codes'] if code in by_code]
        ranks = [candidates.index(doc['id']) + 1 for doc in expected if doc['id'] in candidates]
        item = {'query': case['query'], 'document_hit_at_10': bool(ranks and min(ranks) <= 10),
                'reciprocal_rank': round(1/min(ranks), 3) if ranks else 0, 'citation_valid': False,
                'concept_recall': None, 'relation_recall': None, 'related_recall': None}
        if expected:
            doc = expected[0]
            matching = next((row for row in ranked if row['source_id'] == doc['id']), None)
            item['citation_valid'] = bool(matching and matching['version_id'] == doc['published_version_id']
                and matching['citation']['page'] >= 1 and matching['citation']['excerpt'])
            graph = source_graph('document', UUID(doc['id']), request, identity)['data']
            names = [normalized(row['name']) for row in graph['concepts']]
            gold = [normalized(name) for name in case.get('expected_concepts', [])]
            item['concept_recall'] = round(sum(any(term in name for name in names) for term in gold) / len(gold), 3) if gold else None
            relation_gold = case.get('expected_relations', [])
            if relation_gold:
                node_names = {node['id']: normalized(node['label']) for node in graph['nodes']}
                item['relation_recall'] = round(sum(any(
                    normalized(g['from']) in node_names.get(edge['from'], '') and
                    normalized(g['to']) in node_names.get(edge['to'], '') and edge['type'] == g['type']
                    for edge in graph['edges']) for g in relation_gold) / len(relation_gold), 3)
            related_gold = case.get('expected_related_codes', [])
            if related_gold:
                related_ids = {row['source_id'] for row in related_sources('document', UUID(doc['id']), request, identity)['data']}
                item['related_recall'] = round(sum(by_code[code]['id'] in related_ids for code in related_gold if code in by_code) / len(related_gold), 3)
        findings.append(item)
    foreign = actor(str(uuid4()), user)
    isolated = search(request, 'thử việc', foreign)['data']
    leaked = any(item['source_id'] in {document['id'] for document in documents} for item in isolated['ranked_sources'])
    return {'cases': findings, 'summary': {
        'document_recall_at_10': round(sum(item['document_hit_at_10'] for item in findings) / len(findings), 3),
        'mrr': round(sum(item['reciprocal_rank'] for item in findings) / len(findings), 3),
        'citation_rate': round(sum(item['citation_valid'] for item in findings) / len(findings), 3),
        'concept_recall': round(sum(item['concept_recall'] or 0 for item in findings) / len(findings), 3),
        'tenant_isolation_passed': not leaked}}


if __name__ == '__main__':
    print(json.dumps(evaluate(), ensure_ascii=False, indent=2))
