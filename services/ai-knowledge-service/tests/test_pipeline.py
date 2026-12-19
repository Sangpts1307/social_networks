import base64
from io import BytesIO
import json
import tempfile
import unittest
from hashlib import sha256
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch, MagicMock
from uuid import uuid4

from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session
from docx import Document
from openpyxl import Workbook

from app.models import Base, CuratedConcept, CuratedRelation
from app.services.ingestion import chunks, extract_pages, sync_document
from app.services.proposals import propose
from app.services.hybrid import retrieve


class PipelineTests(unittest.TestCase):
    def test_extract_docx_and_xlsx_with_offsets_and_repeatable_chunks(self):
        doc = Document()
        doc.add_paragraph('Nhân viên cần hoàn thành hồ sơ thử việc.')
        table = doc.add_table(rows=1, cols=2)
        table.cell(0, 0).text = 'Hợp đồng'
        table.cell(0, 1).text = 'Nhân sự'
        buffer = BytesIO(); doc.save(buffer)
        pages = extract_pages('quy-trinh.docx', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', buffer.getvalue())
        self.assertIn('Hợp đồng | Nhân sự', pages[0])
        first = list(chunks(pages, limit=25, overlap=5))
        self.assertEqual(first, list(chunks(pages, limit=25, overlap=5)))
        self.assertTrue(all(p['page'] == 1 and p['checksum'] == sha256(p['text'].encode()).hexdigest() for p in first))
        book = Workbook();book.active.append(['Mã', 'Chính sách']);book.active.append(['HR-01', 'Thử việc'])
        buffer = BytesIO();book.save(buffer)
        self.assertIn('HR-01 | Thử việc', extract_pages('hr.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', buffer.getvalue())[0])

    def test_ai_proposals_require_exact_evidence_and_track_versions(self):
        with tempfile.TemporaryDirectory() as directory:
            url = 'sqlite:///' + str(Path(directory) / 'proposals.sqlite')
            engine = create_engine(url)
            Base.metadata.create_all(engine)
            source = {'organization_id': str(uuid4()), 'source_id': str(uuid4()), 'title': 'Thử việc',
                      'summary': 'Nhân sự', 'updated_at': '2026-12-18 00:00:00', 'version_id': str(uuid4()),
                      'sha256': sha256(b'demo').hexdigest()}
            text = 'Nhân viên mới hoàn thành hồ sơ thử việc trước khi ký hợp đồng.'
            output = {'concepts': [
                {'name': 'Thử việc', 'description': 'Giai đoạn làm quen', 'evidence': 'hồ sơ thử việc'},
                {'name': 'Hợp đồng', 'description': 'Thỏa thuận lao động', 'evidence': 'hợp đồng'},
                {'name': 'Sai', 'description': 'Không có nguồn', 'evidence': 'không tồn tại'}],
                'relations': [{'from': 'Thử việc', 'to': 'Hợp đồng', 'type': 'PREREQUISITE', 'evidence': 'trước khi ký hợp đồng'}]}
            with patch('app.services.proposals.get_settings', return_value=SimpleNamespace(database_url=url)), patch('app.services.proposals.generate_suggestion', return_value=json.dumps(output)):
                self.assertEqual(propose(source, [{'text': text}])['concepts'], 2)
                self.assertEqual(propose(source, [{'text': text}])['concepts'], 0)
                source['version_id'] = str(uuid4())
                self.assertEqual(propose(source, [{'text': text}])['concepts'], 2)
            with Session(engine) as db:
                cs = db.scalars(select(CuratedConcept)).all()
                rs = db.scalars(select(CuratedRelation)).all()
                self.assertEqual(len(cs), 4)
                self.assertEqual(len(rs), 2)
                self.assertEqual(sum(x.status == 'revoked' for x in cs), 2)
            engine.dispose()

    def test_hybrid_rechecks_acl_and_published_version(self):
        org, source_id, version = str(uuid4()), str(uuid4()), str(uuid4())
        row = {'id': source_id, 'version': version, 'title': 'Thử việc',
               'text': 'Nhân viên thử việc', 'page': 1, 'offset': 0, 'embedding': None}
        driver = MagicMock()
        driver.__enter__.return_value.execute_query.return_value = ([row], None, None)
        identity = {'organization': org}
        settings = SimpleNamespace(neo4j_uri='bolt://test', neo4j_username='u', neo4j_password='p')
        with patch('app.services.hybrid.get_settings', return_value=settings), patch('app.services.hybrid.embed', return_value=None), patch('app.services.hybrid.GraphDatabase.driver', return_value=driver), patch('app.api.routes.assistant.learning_get', return_value={'data': {'published_version_id': str(uuid4())}}):
            self.assertEqual(retrieve('thử việc', identity, None)[0], [])
        with patch('app.services.hybrid.get_settings', return_value=settings), patch('app.services.hybrid.embed', return_value=None), patch('app.services.hybrid.GraphDatabase.driver', return_value=driver), patch('app.api.routes.assistant.learning_get', return_value={'data': {'published_version_id': version}}):
            results, mode = retrieve('thử việc', identity, None)
            self.assertEqual(mode, 'lexical')
            self.assertEqual(results[0]['citation']['page'], 1)


if __name__ == '__main__':
    unittest.main()
