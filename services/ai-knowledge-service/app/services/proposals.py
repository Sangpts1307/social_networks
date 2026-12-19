"""Generate reviewable concepts and relations from indexed source excerpts."""
import json
from hashlib import sha256
from uuid import uuid4
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session
from app.core.config import get_settings
from app.models.curated_concept import CuratedConcept
from app.models.curated_relation import CuratedRelation
from app.services.provider import generate_suggestion

SERVICE_ACTOR = '00000000-0000-4000-8000-000000000001'


def snapshot_hash(source):
    payload = source['version_id'] + source['sha256'] + source['title'] + (source.get('summary') or '')
    return sha256(payload.encode()).hexdigest()


def revoke_source(organization_id, source_id, digest=None):
    engine = create_engine(get_settings().database_url, pool_pre_ping=True)
    try:
        with Session(engine) as db:
            for model in (CuratedConcept, CuratedRelation):
                rows = db.scalars(select(model).where(model.organization_id == organization_id,
                    model.source_type == 'document', model.source_id == source_id)).all()
                for row in rows:
                    if digest is None or row.source_hash != digest:
                        row.status = 'revoked'
                db.commit()
    finally:
        engine.dispose()


def propose(source, pieces):
    digest = snapshot_hash(source)
    revoke_source(source['organization_id'], source['source_id'], digest)
    engine = create_engine(get_settings().database_url, pool_pre_ping=True)
    try:
        with Session(engine) as db:
            prior = db.scalar(select(CuratedConcept.id).where(CuratedConcept.organization_id == source['organization_id'],
                CuratedConcept.source_type == 'document', CuratedConcept.source_id == source['source_id'],
                CuratedConcept.source_hash == digest).limit(1))
            if prior:
                return {'concepts': 0, 'relations': 0, 'ready': True}
    finally:
        engine.dispose()
    text = '\n'.join(piece['text'] for piece in pieces[:10])[:15000]
    if not text:
        return {'concepts': 0, 'relations': 0, 'ready': False}
    try:
        raw = generate_suggestion(text, 'knowledge_json').strip()
        if raw.startswith('```'):
            raw = raw.split('\n', 1)[1].rsplit('```', 1)[0]
        output = json.loads(raw)
        concepts = output.get('concepts', [])[:8]
        relations = output.get('relations', [])[:8]
    except Exception:
        return {'concepts': 0, 'relations': 0, 'ready': False}
    digest = snapshot_hash(source)
    engine = create_engine(get_settings().database_url, pool_pre_ping=True)
    counts = {'concepts': 0, 'relations': 0}
    try:
        with Session(engine) as db:
            existing = db.scalars(select(CuratedConcept).where(CuratedConcept.organization_id == source['organization_id'],
                CuratedConcept.source_type == 'document', CuratedConcept.source_id == source['source_id'])).all()
            for row in existing:
                if row.source_hash != digest:
                    row.status = 'revoked'
            existing_relations = db.scalars(select(CuratedRelation).where(CuratedRelation.organization_id == source['organization_id'],
                CuratedRelation.source_type == 'document', CuratedRelation.source_id == source['source_id'])).all()
            for row in existing_relations:
                if row.source_hash != digest:
                    row.status = 'revoked'
            names = set()
            for candidate in concepts:
                if not isinstance(candidate, dict):
                    continue
                name = str(candidate.get('name', '')).strip()[:200]
                description = str(candidate.get('description', '')).strip()[:4000]
                evidence = str(candidate.get('evidence', '')).strip()[:1000]
                if len(name) < 2 or len(description) < 2 or not evidence or evidence not in text:
                    continue
                names.add(name)
                if any(row.name == name and row.source_hash == digest for row in existing):
                    continue
                db.add(CuratedConcept(id=str(uuid4()), organization_id=source['organization_id'],
                    source_type='document', source_id=source['source_id'], source_hash=digest,
                    name=name, description=description, evidence=evidence, status='pending', proposed_by=SERVICE_ACTOR))
                counts['concepts'] += 1
            for candidate in relations:
                if not isinstance(candidate, dict):
                    continue
                origin, target = str(candidate.get('from', '')).strip(), str(candidate.get('to', '')).strip()
                kind = candidate.get('type')
                evidence = str(candidate.get('evidence', '')).strip()[:1000]
                if origin not in names or target not in names or origin == target or kind not in ('PREREQUISITE', 'RELATED_TO', 'PART_OF') or not evidence or evidence not in text:
                    continue
                if any(row.from_name == origin and row.to_name == target and row.relation_type == kind and row.source_hash == digest for row in existing_relations):
                    continue
                db.add(CuratedRelation(id=str(uuid4()), organization_id=source['organization_id'],
                    source_type='document', source_id=source['source_id'], source_hash=digest,
                    from_name=origin, to_name=target, relation_type=kind, evidence=evidence,
                    status='pending', proposed_by=SERVICE_ACTOR))
                counts['relations'] += 1
            db.commit()
    finally:
        engine.dispose()
    return {**counts, 'ready': True}
