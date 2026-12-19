"""Repair approved demo graph edges after switching to stable file-version hashes.

Run after Alembic migrations. Checks the live Learning source version/checksum before
changing approved proposal provenance; leaves unrelated or stale rows untouched.
"""
from hashlib import sha256
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session
from neo4j import GraphDatabase

from app.core.config import get_settings
from app.models.curated_concept import CuratedConcept
from app.models.curated_relation import CuratedRelation
from app.services.ingestion import learning_internal


def repair():
    settings = get_settings()
    engine = create_engine(settings.database_url, pool_pre_ping=True)
    counts = {'sources': 0, 'concepts': 0, 'relations': 0, 'skipped': 0}
    try:
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            sources, _, _ = driver.execute_query('''
                MATCH (s:KnowledgeSource {source_type:'document'})-[:HAS_CONCEPT]->(:CuratedConcept)
                RETURN DISTINCT s.organization_id AS org, s.source_id AS id, s.version_id AS version,
                       s.file_sha256 AS file_hash, s.title AS title, s.summary AS summary,
                       s.ingestion_hash AS ingestion_hash
            ''')
            for source in sources:
                try:
                    current = learning_internal('sources/' + source['org'] + '/' + source['id'])
                    if not current['active'] or current['version_id'] != source['version'] or current['sha256'] != source['file_hash']:
                        counts['skipped'] += 1
                        continue
                    digest = sha256((current['version_id'] + current['sha256'] + current['title'] + (current['summary'] or '')).encode()).hexdigest()
                    if digest != source['ingestion_hash']:
                        counts['skipped'] += 1
                        continue
                    graph_concepts, _, _ = driver.execute_query('''
                        MATCH (:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})-[:HAS_CONCEPT]->(c:CuratedConcept)
                        RETURN DISTINCT c.name AS name
                    ''', org=source['org'], id=source['id'])
                    names = {row['name'] for row in graph_concepts}
                    graph_relations, _, _ = driver.execute_query('''
                        MATCH (a:CuratedConcept {organization_id:$org})-[r:CURATED_RELATION {source_id:$id}]->(b:CuratedConcept {organization_id:$org})
                        RETURN a.name AS origin, b.name AS target, coalesce(r.type,r.relation_type) AS kind
                    ''', org=source['org'], id=source['id'])
                    keys = {(row['origin'], row['target'], row['kind']) for row in graph_relations}
                    with Session(engine) as db:
                        concepts = db.scalars(select(CuratedConcept).where(CuratedConcept.organization_id == source['org'],
                            CuratedConcept.source_type == 'document', CuratedConcept.source_id == source['id'],
                            CuratedConcept.status == 'approved')).all()
                        relations = db.scalars(select(CuratedRelation).where(CuratedRelation.organization_id == source['org'],
                            CuratedRelation.source_type == 'document', CuratedRelation.source_id == source['id'],
                            CuratedRelation.status == 'approved')).all()
                        matched_concepts = [row for row in concepts if row.name in names]
                        matched_relations = [row for row in relations if (row.from_name, row.to_name, row.relation_type) in keys]
                        for row in matched_concepts:
                            row.source_hash = digest
                        for row in matched_relations:
                            row.source_hash = digest
                        db.commit()
                        driver.execute_query('''
                            MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})
                            SET s.source_hash=$digest
                        ''', org=source['org'], id=source['id'], digest=digest)
                        for row in matched_concepts:
                            driver.execute_query('''
                                MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})-[r:HAS_CONCEPT]->(c:CuratedConcept {organization_id:$org})
                                WHERE c.name=$name
                                SET r.source_hash=$digest, r.proposal_id=$proposal_id, r.evidence=$evidence
                            ''', org=source['org'], id=source['id'], name=row.name, digest=digest,
                                 proposal_id=row.id, evidence=row.evidence or '')
                        for row in matched_relations:
                            driver.execute_query('''
                                MATCH (a:CuratedConcept {organization_id:$org, name:$from_name})-[r:CURATED_RELATION {source_id:$id}]->(b:CuratedConcept {organization_id:$org, name:$to_name})
                                WHERE coalesce(r.type,r.relation_type)=$kind
                                SET r.source_hash=$digest, r.type=$kind, r.relation_id=$relation_id
                            ''', org=source['org'], id=source['id'], from_name=row.from_name, to_name=row.to_name,
                                 kind=row.relation_type, digest=digest, relation_id=row.id)
                    counts['sources'] += 1
                    counts['concepts'] += len(matched_concepts)
                    counts['relations'] += len(matched_relations)
                except Exception:
                    counts['skipped'] += 1
            driver.execute_query('MATCH ()-[r:HAS_CONCEPT]->() WHERE r.proposal_id IS NULL DELETE r')
            driver.execute_query('MATCH ()-[r:CURATED_RELATION]->() WHERE r.relation_id IS NULL DELETE r')
    finally:
        engine.dispose()
    return counts


if __name__ == '__main__':
    print(repair())
