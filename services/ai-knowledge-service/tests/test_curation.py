import asyncio
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from fastapi import HTTPException
from unittest.mock import patch

from sqlalchemy import create_engine
from sqlalchemy.orm import Session

from app.main import app
from app.models import Base
from app.api.routes.assistant import actor
from app.api.routes.curation import db_session
from test_assistant import http_request


class CurationTests(unittest.TestCase):
    def test_related_sources_excludes_unreadable_or_changed_sources(self):
        from app.api.routes.curation import related_sources, source_snapshot
        from uuid import UUID
        source_id = UUID('70000000-0000-4000-8000-000000000001')
        allowed = '70000000-0000-4000-8000-000000000002'
        denied = '70000000-0000-4000-8000-000000000003'
        identity = {'organization': '10000000-0000-4000-8000-000000000001'}
        rows = [{'source_type': 'document', 'source_id': allowed, 'source_hash': 'current', 'shared_concepts': ['Thử việc']},
                {'source_type': 'document', 'source_id': denied, 'source_hash': 'current', 'shared_concepts': ['Thử việc']}]
        def snapshot(kind, source, *args):
            if str(source) == denied:
                raise HTTPException(403)
            return 'current'
        with patch('app.api.routes.curation.source_snapshot', side_effect=snapshot), \
             patch('app.api.routes.curation.learning_get', return_value={'data': {'title': 'Tài liệu thử việc'}}), \
             patch('app.api.routes.curation.get_settings', return_value=SimpleNamespace(neo4j_uri='bolt://test', neo4j_username='u', neo4j_password='p')), \
             patch('app.api.routes.curation.GraphDatabase.driver') as driver:
            driver.return_value.__enter__.return_value.execute_query.return_value = (rows, None, None)
            result = related_sources('document', source_id, None, identity)
        self.assertEqual([item['source_id'] for item in result['data']], [allowed])

    def setUp(self):
        self.file = tempfile.TemporaryDirectory()
        self.engine = create_engine('sqlite:///' + str(Path(self.file.name) / 'curation.sqlite'))
        Base.metadata.create_all(self.engine)
        app.dependency_overrides[actor] = lambda: {'user': '30000000-0000-4000-8000-000000000001',
            'organization': '10000000-0000-4000-8000-000000000001', 'context': {}}
        app.dependency_overrides[db_session] = self.session
        self.source = {'data': {'title': 'Quy trình', 'body_plaintext': 'Nội dung', 'summary': ''}}

    def tearDown(self):
        app.dependency_overrides.clear()
        self.engine.dispose()
        self.file.cleanup()

    def session(self):
        with Session(self.engine) as db:
            yield db

    def call(self, path, method='GET', body=None, reviewer=False):
        headers = {'x-authenticated-permissions': 'ai.curation.review'} if reviewer else {}
        return asyncio.run(http_request(path, headers, body, method))

    def test_proposal_review_acl_and_stale_source(self):
        source_id = '70000000-0000-4000-8000-000000000001'
        body = {'source_type': 'document', 'source_id': source_id, 'name': 'Quy trình', 'description': 'Mô tả khái niệm'}
        with patch('app.api.routes.curation.learning_get', return_value=self.source):
            status, result = self.call('/api/v1/ai/curation/concepts', 'POST', body)
            self.assertEqual(status, 201)
            concept_id = result['data']['id']
            self.assertEqual(self.call('/api/v1/ai/curation/pending')[0], 403)
            self.assertEqual(len(self.call('/api/v1/ai/curation/pending', reviewer=True)[1]['data']), 1)
            self.assertEqual(self.call('/api/v1/ai/curation/concepts/' + concept_id + '/review', 'POST', {'decision': 'approve'})[0], 403)
            self.source['data']['body_plaintext'] = 'Đã sửa'
            self.assertEqual(self.call('/api/v1/ai/curation/concepts/' + concept_id + '/review', 'POST', {'decision': 'approve'}, True)[0], 409)
            self.source['data']['body_plaintext'] = 'Nội dung'
            status, result = self.call('/api/v1/ai/curation/concepts/' + concept_id + '/review', 'POST', {'decision': 'approve'}, True)
            self.assertEqual(status, 200)
            self.assertEqual(result['data']['status'], 'approved')
            status, result = self.call('/api/v1/ai/curation/concepts?source_type=document&source_id=' + source_id)
            self.assertEqual(status, 200)
            self.assertEqual(len(result['data']), 1)
            with patch('app.api.routes.curation.GraphDatabase.driver') as driver:
                status, result = self.call('/api/v1/ai/curation/concepts/' + concept_id + '/sync', 'POST', {}, True)
                self.assertEqual(status, 200)
                self.assertTrue(result['data']['graph_synced'])
                self.assertEqual(driver.return_value.__enter__.return_value.execute_query.call_count, 1)

    def test_relation_requires_approved_concepts_and_syncs_provenance(self):
        source_id = '70000000-0000-4000-8000-000000000001'
        with patch('app.api.routes.curation.learning_get', return_value=self.source):
            ids = []
            for name in ('Thử việc', 'Hợp đồng'):
                status, result = self.call('/api/v1/ai/curation/concepts', 'POST',
                    {'source_type': 'document', 'source_id': source_id, 'name': name, 'description': name + ' trong quy trình', 'evidence': name})
                self.assertEqual(status, 201)
                ids.append(result['data']['id'])
            status, result = self.call('/api/v1/ai/curation/relations', 'POST',
                {'source_type': 'document', 'source_id': source_id, 'from_name': 'Thử việc', 'to_name': 'Hợp đồng',
                 'relation_type': 'PREREQUISITE', 'evidence': 'trước khi ký hợp đồng'})
            self.assertEqual(status, 201)
            relation_id = result['data']['id']
            self.assertEqual(self.call('/api/v1/ai/curation/relations/' + relation_id + '/review', 'POST',
                {'decision': 'approve'}, True)[0], 409)
            for concept_id in ids:
                self.assertEqual(self.call('/api/v1/ai/curation/concepts/' + concept_id + '/review', 'POST',
                    {'decision': 'approve'}, True)[0], 200)
            self.assertEqual(self.call('/api/v1/ai/curation/relations/' + relation_id + '/review', 'POST',
                {'decision': 'approve'}, True)[0], 200)
            with patch('app.api.routes.curation.GraphDatabase.driver') as driver:
                for concept_id in ids:
                    self.assertEqual(self.call('/api/v1/ai/curation/concepts/' + concept_id + '/sync', 'POST', {}, True)[0], 200)
                status, result = self.call('/api/v1/ai/curation/relations/' + relation_id + '/sync', 'POST', {}, True)
                self.assertEqual(status, 200)
                self.assertTrue(result['data']['graph_synced'])
                self.assertEqual(driver.return_value.__enter__.return_value.execute_query.call_count, 3)
            status, graph = self.call('/api/v1/ai/curation/graph/approved')
            self.assertEqual(status, 200)
            self.assertEqual(len(graph['data']['concepts']), 2)
            self.assertEqual(len(graph['data']['relations']), 1)


    def test_approved_concepts_can_be_merged_into_canonical_target(self):
        source_id = '70000000-0000-4000-8000-000000000001'
        with patch('app.api.routes.curation.learning_get', return_value=self.source):
            ids = []
            for name in ('Nhận việc', 'Hội nhập'):
                status, result = self.call('/api/v1/ai/curation/concepts', 'POST',
                    {'source_type': 'document', 'source_id': source_id, 'name': name, 'description': name + ' nhân sự'})
                self.assertEqual(status, 201)
                ids.append(result['data']['id'])
                self.assertEqual(self.call('/api/v1/ai/curation/concepts/' + ids[-1] + '/review', 'POST',
                    {'decision': 'approve'}, True)[0], 200)
            with patch('app.api.routes.curation.GraphDatabase.driver') as driver:
                status, result = self.call('/api/v1/ai/curation/concepts/' + ids[0] + '/merge', 'POST',
                    {'target_id': ids[1]}, True)
                self.assertEqual(status, 200)
                self.assertTrue(result['data']['merged'])
                self.assertEqual(driver.return_value.__enter__.return_value.execute_query.call_count, 6)
            status, result = self.call('/api/v1/ai/curation/concepts/approved', reviewer=True)
            self.assertEqual(status, 200)
            self.assertEqual([item['name'] for item in result['data']], ['Hội nhập'])


if __name__ == '__main__':
    unittest.main()
