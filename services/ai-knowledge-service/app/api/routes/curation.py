"""Human-reviewed concept curation; every source read is checked by Learning."""
import hashlib
from datetime import datetime, timezone
from typing import Literal
from uuid import UUID, uuid4, uuid5, NAMESPACE_URL

from fastapi import APIRouter, Depends, HTTPException, Request
from neo4j import GraphDatabase
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import create_engine, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.api.routes.assistant import actor, learning_get
from app.core.config import get_settings
from app.models.curated_concept import CuratedConcept
from app.models.concept_alias import ConceptAlias

router = APIRouter(prefix="/ai/curation", tags=["AI curation"], dependencies=[Depends(actor)])


def canonical_concept_id(organization_id: str, name: str) -> str:
    return str(uuid5(NAMESPACE_URL, organization_id + ':' + name.strip().casefold()))


def resolved_concept_id(db: Session, organization_id: str, name: str) -> str:
    alias = db.scalar(select(ConceptAlias).where(ConceptAlias.organization_id == organization_id,
        ConceptAlias.alias_key == name.strip().casefold()))
    return canonical_concept_id(organization_id, alias.target_name if alias else name)


@router.get("/sources/{source_type}/{source_id}/related")
def related_sources(source_type: Literal["question", "document"], source_id: UUID,
                    request: Request, identity: dict = Depends(actor)):
    """Find shared curated concepts and recheck every result with Learning."""
    digest = source_snapshot(source_type, source_id, identity, request)
    settings = get_settings()
    try:
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            records, _, _ = driver.execute_query("""
                MATCH (origin:KnowledgeSource {organization_id: $org, source_type: $source_type,
                                               source_id: $source_id, source_hash: $source_hash})
                      -[:HAS_CONCEPT]->(concept:CuratedConcept {organization_id: $org})
                      <-[:HAS_CONCEPT]-(related:KnowledgeSource {organization_id: $org})
                WHERE related.source_id <> $source_id OR related.source_type <> $source_type
                RETURN related.source_type AS source_type, related.source_id AS source_id,
                       related.source_hash AS source_hash,
                       collect(DISTINCT concept.name) AS shared_concepts
                ORDER BY size(shared_concepts) DESC LIMIT 50
            """, org=identity["organization"], source_type=source_type,
                 source_id=str(source_id), source_hash=digest)
    except Exception:
        raise HTTPException(502, "Neo4j unavailable.") from None
    visible = []
    for row in records:
        if row["source_type"] not in ("question", "document"):
            continue
        try:
            candidate_id = UUID(row["source_id"])
            current_hash = source_snapshot(row["source_type"], candidate_id, identity, request)
        except (HTTPException, ValueError, TypeError):
            continue
        if current_hash == row["source_hash"]:
            path = "/questions/" if row["source_type"] == "question" else "/knowledge-items/"
            try:
                title = learning_get(path + str(candidate_id), identity, request)["data"].get("title", "")
            except HTTPException:
                continue
            visible.append({"source_type": row["source_type"], "source_id": row["source_id"],
                            "title": title, "shared_concepts": row["shared_concepts"]})
        if len(visible) == 20:
            break
    return {"data": visible}


@router.get("/sources/{source_type}/{source_id}/graph")
def source_graph(source_type: Literal["question", "document"], source_id: UUID,
                 request: Request, identity: dict = Depends(actor)):
    """Return only a graph whose source Learning still permits this caller to read."""
    digest = source_snapshot(source_type, source_id, identity, request)
    settings = get_settings()
    try:
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            records, _, _ = driver.execute_query("""
                MATCH (s:KnowledgeSource {organization_id: $org, source_type: $source_type,
                                          source_id: $source_id, source_hash: $source_hash})
                      -[:HAS_CONCEPT]->(c:CuratedConcept {organization_id: $org})
                RETURN c.concept_id AS id, c.name AS name, c.description AS description
                ORDER BY name LIMIT 100
            """, org=identity["organization"], source_type=source_type,
                 source_id=str(source_id), source_hash=digest)
    except Exception:
        raise HTTPException(502, "Neo4j unavailable.") from None
    path = "/questions/" if source_type == "question" else "/knowledge-items/"
    current = learning_get(path + str(source_id), identity, request)["data"]
    nodes = [{"id": str(source_id), "type": source_type, "label": current.get("title", source_type)}]
    edges = []
    if source_type == "document":
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            basics, _, _ = driver.execute_query("""
                MATCH (s:KnowledgeSource {organization_id:$org, source_type:'document', source_id:$id})-[r:IN_TOPIC|IN_CATEGORY|CONTRIBUTED_BY|IN_UNIT]->(n)
                WHERE s.version_id=$version
                RETURN type(r) AS relation, labels(n)[0] AS label,
                       coalesce(n.topic_id,n.category_id,n.user_id,n.org_unit_id) AS id
            """, org=identity["organization"], id=str(source_id), version=current.get("published_version_id"))
        type_names = {"KnowledgeTopic": "topic", "KnowledgeCategory": "category",
                      "KnowledgePerson": "person", "KnowledgeOrgUnit": "org_unit"}
        for row in basics:
            if not row["id"]:
                continue
            target = row["label"] + ':' + row["id"]
            nodes.append({"id": target, "type": type_names.get(row["label"], "taxonomy"), "label": row["id"]})
            edges.append({"from": str(source_id), "to": target, "type": row["relation"]})
    for row in records:
        nodes.append({"id": row["id"], "type": "concept", "label": row["name"]})
        edges.append({"from": str(source_id), "to": row["id"], "type": "HAS_CONCEPT"})
    try:
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            relation_rows, _, _ = driver.execute_query("""
                MATCH (a:CuratedConcept {organization_id:$org})-[r:CURATED_RELATION {source_id:$source_id, source_hash:$hash}]->(b:CuratedConcept {organization_id:$org})
                RETURN a.concept_id AS a, b.concept_id AS b, r.type AS type, r.evidence AS evidence
                LIMIT 100
            """, org=identity["organization"], source_id=str(source_id), hash=digest)
        visible_ids = {row["id"] for row in records}
        edges += [{"from": r["a"], "to": r["b"], "type": r["type"], "evidence": r["evidence"]}
                  for r in relation_rows if r["a"] in visible_ids and r["b"] in visible_ids]
    except Exception:
        pass
    return {"data": {"source": {"type": source_type, "id": str(source_id)}, "nodes": nodes, "edges": edges,
                     "concepts": [{"id": row["id"], "name": row["name"],
                                   "description": row["description"]} for row in records]}}


def db_session():
    engine = create_engine(get_settings().database_url, pool_pre_ping=True)
    try:
        with Session(engine) as session:
            yield session
    finally:
        engine.dispose()


def source_snapshot(source_type: str, source_id: UUID, identity: dict, request: Request) -> str:
    path = "/questions/" if source_type == "question" else "/knowledge-items/"
    source = learning_get(path + str(source_id), identity, request)["data"]
    if source_type == "document" and source.get("published_version_id") and source.get("sha256"):
        payload = source["published_version_id"] + source["sha256"] + source["title"] + (source.get("summary") or "")
        return hashlib.sha256(payload.encode()).hexdigest()
    text = "\n".join(str(source.get(field) or "") for field in
                     ("title", "body_plaintext", "summary", "updated_at", "version_id", "latest_version_id", "published_version_id", "sha256"))
    return hashlib.sha256(text.encode()).hexdigest()


def reviewer(request: Request):
    if "ai.curation.review" not in request.headers.get("x-authenticated-permissions", "").split():
        raise HTTPException(403, "Curation review permission required.")


def record(row: CuratedConcept) -> dict:
    return {"id": row.id, "source_type": row.source_type, "source_id": row.source_id,
            "name": row.name, "description": row.description, "evidence": row.evidence, "status": row.status,
            "source_hash": row.source_hash, "proposed_by": row.proposed_by, "merged_into_id": row.merged_into_id,
            "reviewed_by": row.reviewed_by, "graph_synced": row.graph_synced_at is not None}


class Proposal(BaseModel):
    source_type: Literal["question", "document"]
    source_id: UUID
    name: str = Field(min_length=2, max_length=200)
    description: str = Field(min_length=2, max_length=4000)
    evidence: str | None = Field(default=None, max_length=1000)

    @field_validator("name", "description")
    @classmethod
    def nonempty(cls, value: str) -> str:
        value = value.strip()
        if len(value) < 2:
            raise ValueError("At least two non-space characters are required.")
        return value


@router.post("/concepts", status_code=201)
def propose(body: Proposal, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    digest = source_snapshot(body.source_type, body.source_id, identity, request)
    row = CuratedConcept(id=str(uuid4()), organization_id=identity["organization"], source_type=body.source_type,
                         source_id=str(body.source_id), source_hash=digest, name=body.name.strip(),
                         description=body.description.strip(), evidence=body.evidence, status="pending", proposed_by=identity["user"])
    db.add(row)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Concept already proposed for this source.") from None
    return {"data": record(row)}


@router.get("/concepts")
def list_concepts(source_type: Literal["question", "document"], source_id: UUID, request: Request,
                  identity: dict = Depends(actor), db: Session = Depends(db_session)):
    digest = source_snapshot(source_type, source_id, identity, request)
    rows = db.scalars(select(CuratedConcept).where(CuratedConcept.organization_id == identity["organization"],
        CuratedConcept.source_type == source_type, CuratedConcept.source_id == str(source_id),
        CuratedConcept.status == "approved", CuratedConcept.source_hash == digest)
        .order_by(CuratedConcept.name).limit(100)).all()
    return {"data": [record(row) for row in rows]}


@router.get("/pending", dependencies=[Depends(reviewer)])
def pending(identity: dict = Depends(actor), db: Session = Depends(db_session)):
    rows = db.scalars(select(CuratedConcept).where(CuratedConcept.organization_id == identity["organization"],
        CuratedConcept.status == "pending").order_by(CuratedConcept.created_at).limit(100)).all()
    return {"data": [record(row) for row in rows]}


@router.get("/graph/approved")
def approved_graph(identity: dict = Depends(actor), db: Session = Depends(db_session)):
    org = identity["organization"]
    concepts = db.scalars(select(CuratedConcept).where(
        CuratedConcept.organization_id == org,
        CuratedConcept.status == "approved",
        CuratedConcept.graph_synced_at.is_not(None),
    ).order_by(CuratedConcept.name).limit(500)).all()
    relations = db.scalars(select(CuratedRelation).where(
        CuratedRelation.organization_id == org,
        CuratedRelation.status == "approved",
        CuratedRelation.graph_synced_at.is_not(None),
    ).limit(500)).all()
    return {"data": {
        "concepts": [{
            "id": canonical_concept_id(org, row.name),
            "name": row.name,
            "description": row.description,
            "evidence": row.evidence,
            "source_type": row.source_type,
            "source_id": row.source_id,
        } for row in concepts],
        "relations": [{
            "id": row.id,
            "from_id": canonical_concept_id(org, row.from_name),
            "to_id": canonical_concept_id(org, row.to_name),
            "from_name": row.from_name,
            "to_name": row.to_name,
            "type": row.relation_type,
            "evidence": row.evidence,
            "source_type": row.source_type,
            "source_id": row.source_id,
        } for row in relations],
    }}


class Decision(BaseModel):
    decision: Literal["approve", "reject"]


@router.post("/concepts/{concept_id}/review", dependencies=[Depends(reviewer)])
def review(concept_id: UUID, body: Decision, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedConcept).where(CuratedConcept.id == str(concept_id),
        CuratedConcept.organization_id == identity["organization"]).with_for_update())
    if row is None:
        raise HTTPException(404, "Concept not found.")
    if row.status != "pending":
        raise HTTPException(409, "Concept already reviewed.")
    digest = source_snapshot(row.source_type, UUID(row.source_id), identity, request)
    if digest != row.source_hash:
        raise HTTPException(409, "Source changed; submit a new proposal.")
    row.status = "approved" if body.decision == "approve" else "rejected"
    row.reviewed_by = identity["user"]
    row.reviewed_at = datetime.now(timezone.utc)
    db.commit()
    return {"data": record(row)}


@router.post("/concepts/{concept_id}/sync", dependencies=[Depends(reviewer)])
def sync(concept_id: UUID, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedConcept).where(CuratedConcept.id == str(concept_id),
        CuratedConcept.organization_id == identity["organization"]))
    if row is None:
        raise HTTPException(404, "Concept not found.")
    if row.status != "approved":
        raise HTTPException(409, "Only approved concepts can be synced.")
    digest = source_snapshot(row.source_type, UUID(row.source_id), identity, request)
    if digest != row.source_hash:
        raise HTTPException(409, "Source changed; graph sync stopped.")
    alias = db.scalar(select(ConceptAlias).where(ConceptAlias.organization_id == row.organization_id,
        ConceptAlias.alias_key == row.name.casefold()))
    target = db.get(CuratedConcept, alias.target_concept_id) if alias else None
    display_name = alias.target_name if alias else row.name
    description = target.description if target else row.description
    settings = get_settings()
    try:
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            driver.execute_query("""
                MERGE (s:KnowledgeSource {organization_id: $org, source_type: $source_type, source_id: $source_id})
                SET s.source_hash = $source_hash
                MERGE (c:CuratedConcept {organization_id: $org, concept_id: $concept_id})
                SET c.name = $name, c.description = $description
                MERGE (s)-[r:HAS_CONCEPT {proposal_id:$proposal_id}]->(c)
                SET r.source_hash=$source_hash, r.evidence=$evidence
            """, org=row.organization_id, source_type=row.source_type, source_id=row.source_id,
                source_hash=row.source_hash, concept_id=resolved_concept_id(db, row.organization_id, row.name),
                proposal_id=row.id, evidence=row.evidence or '', name=display_name, description=description)
    except Exception:
        raise HTTPException(502, "Neo4j unavailable; retry sync.") from None
    row.graph_synced_at = datetime.now(timezone.utc)
    db.commit()
    return {"data": record(row)}

from app.models.curated_relation import CuratedRelation


def relation_record(row: CuratedRelation) -> dict:
    return {'id': row.id, 'source_type': row.source_type, 'source_id': row.source_id,
            'from': row.from_name, 'to': row.to_name, 'type': row.relation_type,
            'evidence': row.evidence, 'status': row.status, 'source_hash': row.source_hash,
            'reviewed_by': row.reviewed_by, 'graph_synced': row.graph_synced_at is not None}


class RelationProposal(BaseModel):
    source_type: Literal['question', 'document']
    source_id: UUID
    from_name: str = Field(min_length=2, max_length=200)
    to_name: str = Field(min_length=2, max_length=200)
    relation_type: Literal['PREREQUISITE', 'RELATED_TO', 'PART_OF']
    evidence: str = Field(min_length=2, max_length=1000)


@router.post('/relations', status_code=201)
def propose_relation(body: RelationProposal, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    digest = source_snapshot(body.source_type, body.source_id, identity, request)
    if body.from_name.strip() == body.to_name.strip():
        raise HTTPException(422, 'Relation endpoints must differ.')
    row = CuratedRelation(id=str(uuid4()), organization_id=identity['organization'], source_type=body.source_type,
        source_id=str(body.source_id), source_hash=digest, from_name=body.from_name.strip(),
        to_name=body.to_name.strip(), relation_type=body.relation_type,
        evidence=body.evidence.strip(), status='pending', proposed_by=identity['user'])
    db.add(row)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, 'Relation already proposed.') from None
    return {'data': relation_record(row)}


@router.get('/relations')
def list_relations(source_type: Literal['question', 'document'], source_id: UUID, request: Request,
                   identity: dict = Depends(actor), db: Session = Depends(db_session)):
    digest = source_snapshot(source_type, source_id, identity, request)
    rows = db.scalars(select(CuratedRelation).where(CuratedRelation.organization_id == identity['organization'],
        CuratedRelation.source_type == source_type, CuratedRelation.source_id == str(source_id),
        CuratedRelation.source_hash == digest, CuratedRelation.status == 'approved').limit(100)).all()
    return {'data': [relation_record(row) for row in rows]}


@router.get('/relations/pending', dependencies=[Depends(reviewer)])
def pending_relations(identity: dict = Depends(actor), db: Session = Depends(db_session)):
    rows = db.scalars(select(CuratedRelation).where(CuratedRelation.organization_id == identity['organization'],
        CuratedRelation.status == 'pending').order_by(CuratedRelation.created_at).limit(100)).all()
    return {'data': [relation_record(row) for row in rows]}


@router.post('/relations/{relation_id}/review', dependencies=[Depends(reviewer)])
def review_relation(relation_id: UUID, body: Decision, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedRelation).where(CuratedRelation.id == str(relation_id),
        CuratedRelation.organization_id == identity['organization']).with_for_update())
    if row is None:
        raise HTTPException(404, 'Relation not found.')
    if row.status != 'pending':
        raise HTTPException(409, 'Relation already reviewed.')
    if source_snapshot(row.source_type, UUID(row.source_id), identity, request) != row.source_hash:
        raise HTTPException(409, 'Source changed; submit a new proposal.')
    names = set(db.scalars(select(CuratedConcept.name).where(CuratedConcept.organization_id == row.organization_id,
        CuratedConcept.source_type == row.source_type, CuratedConcept.source_id == row.source_id,
        CuratedConcept.source_hash == row.source_hash, CuratedConcept.status == 'approved')).all())
    if body.decision == 'approve' and (row.from_name not in names or row.to_name not in names):
        raise HTTPException(409, 'Approve both endpoint concepts first.')
    row.status = 'approved' if body.decision == 'approve' else 'rejected'
    row.reviewed_by = identity['user']
    row.reviewed_at = datetime.now(timezone.utc)
    db.commit()
    return {'data': relation_record(row)}


@router.post('/relations/{relation_id}/sync', dependencies=[Depends(reviewer)])
def sync_relation(relation_id: UUID, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedRelation).where(CuratedRelation.id == str(relation_id),
        CuratedRelation.organization_id == identity['organization']))
    if row is None:
        raise HTTPException(404, 'Relation not found.')
    if row.status != 'approved':
        raise HTTPException(409, 'Only approved relations can be synced.')
    if source_snapshot(row.source_type, UUID(row.source_id), identity, request) != row.source_hash:
        raise HTTPException(409, 'Source changed; graph sync stopped.')
    concepts = db.scalars(select(CuratedConcept).where(CuratedConcept.organization_id == row.organization_id,
        CuratedConcept.source_type == row.source_type, CuratedConcept.source_id == row.source_id,
        CuratedConcept.source_hash == row.source_hash, CuratedConcept.status == 'approved',
        CuratedConcept.name.in_([row.from_name, row.to_name]))).all()
    if len(concepts) != 2:
        raise HTTPException(409, 'Both concepts must be approved.')
    by_name = {c.name: resolved_concept_id(db, c.organization_id, c.name) for c in concepts}
    if by_name[row.from_name] == by_name[row.to_name]:
        raise HTTPException(409, 'Relation endpoints resolve to the same concept.')
    settings = get_settings()
    try:
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            driver.execute_query('''
                MATCH (a:CuratedConcept {organization_id:$org, concept_id:$from_id})
                MATCH (b:CuratedConcept {organization_id:$org, concept_id:$to_id})
                MERGE (a)-[r:CURATED_RELATION {relation_id:$relation_id}]->(b)
                SET r.type=$type, r.evidence=$evidence, r.source_type=$source_type,
                    r.source_id=$source_id, r.source_hash=$source_hash
            ''', org=row.organization_id, from_id=by_name[row.from_name], to_id=by_name[row.to_name],
                 relation_id=row.id, type=row.relation_type, evidence=row.evidence,
                 source_type=row.source_type, source_id=row.source_id, source_hash=row.source_hash)
    except Exception:
        raise HTTPException(502, 'Neo4j unavailable; retry sync.') from None
    row.graph_synced_at = datetime.now(timezone.utc)
    db.commit()
    return {'data': relation_record(row)}

class ConceptEdit(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    description: str = Field(min_length=2, max_length=4000)
    evidence: str | None = Field(default=None, max_length=1000)


@router.patch('/concepts/{concept_id}', dependencies=[Depends(reviewer)])
def edit_concept(concept_id: UUID, body: ConceptEdit, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedConcept).where(CuratedConcept.id == str(concept_id),
        CuratedConcept.organization_id == identity['organization']).with_for_update())
    if row is None:
        raise HTTPException(404, 'Concept not found.')
    if row.status != 'pending':
        raise HTTPException(409, 'Only pending concepts can be edited.')
    if source_snapshot(row.source_type, UUID(row.source_id), identity, request) != row.source_hash:
        raise HTTPException(409, 'Source changed.')
    old_name = row.name
    row.name, row.description, row.evidence = body.name.strip(), body.description.strip(), body.evidence
    for relation in db.scalars(select(CuratedRelation).where(CuratedRelation.organization_id == row.organization_id,
        CuratedRelation.source_type == row.source_type, CuratedRelation.source_id == row.source_id,
        CuratedRelation.source_hash == row.source_hash, CuratedRelation.status == 'pending')).all():
        if relation.from_name == old_name:
            relation.from_name = row.name
        if relation.to_name == old_name:
            relation.to_name = row.name
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, 'Concept name already exists.') from None
    return {'data': record(row)}


@router.post('/concepts/{concept_id}/revoke', dependencies=[Depends(reviewer)])
def revoke_concept(concept_id: UUID, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedConcept).where(CuratedConcept.id == str(concept_id),
        CuratedConcept.organization_id == identity['organization']).with_for_update())
    if row is None:
        raise HTTPException(404, 'Concept not found.')
    row.status = 'revoked'
    row.reviewed_by = identity['user']
    row.reviewed_at = datetime.now(timezone.utc)
    settings = get_settings()
    with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
        driver.execute_query('''
            MATCH (s:KnowledgeSource {organization_id:$org, source_type:$type, source_id:$source_id})
                  -[r:HAS_CONCEPT {proposal_id:$proposal_id}]->(c:CuratedConcept)
            DELETE r
            WITH c WHERE NOT EXISTS { MATCH (:KnowledgeSource)-[:HAS_CONCEPT]->(c) }
            DETACH DELETE c
        ''', org=row.organization_id, type=row.source_type, source_id=row.source_id, proposal_id=row.id)
    db.commit()
    return {'data': record(row)}


class RelationEdit(BaseModel):
    from_name: str = Field(min_length=2, max_length=200)
    to_name: str = Field(min_length=2, max_length=200)
    relation_type: Literal['PREREQUISITE', 'RELATED_TO', 'PART_OF']
    evidence: str = Field(min_length=2, max_length=1000)


@router.patch('/relations/{relation_id}', dependencies=[Depends(reviewer)])
def edit_relation(relation_id: UUID, body: RelationEdit, request: Request, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedRelation).where(CuratedRelation.id == str(relation_id),
        CuratedRelation.organization_id == identity['organization']).with_for_update())
    if row is None:
        raise HTTPException(404, 'Relation not found.')
    if row.status != 'pending':
        raise HTTPException(409, 'Only pending relations can be edited.')
    if source_snapshot(row.source_type, UUID(row.source_id), identity, request) != row.source_hash:
        raise HTTPException(409, 'Source changed.')
    if body.from_name.strip() == body.to_name.strip():
        raise HTTPException(422, 'Relation endpoints must differ.')
    row.from_name, row.to_name = body.from_name.strip(), body.to_name.strip()
    row.relation_type, row.evidence = body.relation_type, body.evidence.strip()
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, 'Relation already exists.') from None
    return {'data': relation_record(row)}


@router.post('/relations/{relation_id}/revoke', dependencies=[Depends(reviewer)])
def revoke_relation(relation_id: UUID, identity: dict = Depends(actor), db: Session = Depends(db_session)):
    row = db.scalar(select(CuratedRelation).where(CuratedRelation.id == str(relation_id),
        CuratedRelation.organization_id == identity['organization']).with_for_update())
    if row is None:
        raise HTTPException(404, 'Relation not found.')
    row.status = 'revoked'
    row.reviewed_by = identity['user']
    row.reviewed_at = datetime.now(timezone.utc)
    settings = get_settings()
    with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
        driver.execute_query('MATCH ()-[r:CURATED_RELATION {relation_id:$id}]->() DELETE r', id=row.id)
    db.commit()
    return {'data': relation_record(row)}


class ConceptMerge(BaseModel):
    target_id: UUID


@router.post('/concepts/{concept_id}/merge', dependencies=[Depends(reviewer)])
def merge_concept(concept_id: UUID, body: ConceptMerge, request: Request,
                  identity: dict = Depends(actor), db: Session = Depends(db_session)):
    """Merge an alias across the organization while retaining source proposal evidence."""
    source = db.scalar(select(CuratedConcept).where(CuratedConcept.id == str(concept_id),
        CuratedConcept.organization_id == identity['organization']).with_for_update())
    target = db.scalar(select(CuratedConcept).where(CuratedConcept.id == str(body.target_id),
        CuratedConcept.organization_id == identity['organization']).with_for_update())
    if source is None or target is None:
        raise HTTPException(404, 'Concept not found.')
    if source.status != 'approved' or target.status != 'approved':
        raise HTTPException(409, 'Both concepts must be approved.')
    if target.merged_into_id:
        raise HTTPException(409, 'Choose the canonical target concept.')
    if source.id == target.id or source.name.casefold() == target.name.casefold():
        raise HTTPException(422, 'Choose two distinct concepts.')
    if source_snapshot(source.source_type, UUID(source.source_id), identity, request) != source.source_hash:
        raise HTTPException(409, 'Source concept is stale.')
    if source_snapshot(target.source_type, UUID(target.source_id), identity, request) != target.source_hash:
        raise HTTPException(409, 'Target concept is stale.')
    old_id = canonical_concept_id(source.organization_id, source.name)
    target_id = resolved_concept_id(db, target.organization_id, target.name)
    if old_id == target_id:
        return {'data': {'alias': source.name, 'canonical': target.name, 'merged': True}}
    alias = db.scalar(select(ConceptAlias).where(ConceptAlias.organization_id == source.organization_id,
        ConceptAlias.alias_key == source.name.casefold()))
    if alias and alias.target_concept_id != target.id:
        raise HTTPException(409, 'Concept is already merged into another target.')
    if not alias:
        db.add(ConceptAlias(id=str(uuid4()), organization_id=source.organization_id,
            alias_key=source.name.casefold(), alias_name=source.name,
            target_concept_id=target.id, target_name=target.name, merged_by=identity['user']))
    rows = db.scalars(select(CuratedConcept).where(CuratedConcept.organization_id == source.organization_id,
        CuratedConcept.name == source.name, CuratedConcept.status == 'approved')).all()
    for row in rows:
        row.merged_into_id = target.id
    for prior in db.scalars(select(ConceptAlias).where(ConceptAlias.organization_id == source.organization_id,
        ConceptAlias.target_name == source.name)).all():
        prior.target_name = target.name
        prior.target_concept_id = target.id
    db.commit()
    settings = get_settings()
    try:
        with GraphDatabase.driver(settings.neo4j_uri, auth=(settings.neo4j_username, settings.neo4j_password)) as driver:
            driver.execute_query('''
                MERGE (target:CuratedConcept {organization_id:$org, concept_id:$target_id})
                SET target.name=$target_name, target.description=$description
            ''', org=source.organization_id, target_id=target_id, target_name=target.name, description=target.description)
            driver.execute_query('''
                MATCH (old:CuratedConcept {organization_id:$org, concept_id:$old_id})
                MATCH (target:CuratedConcept {organization_id:$org, concept_id:$target_id})
                MATCH (s:KnowledgeSource)-[r:HAS_CONCEPT]->(old)
                CREATE (s)-[nr:HAS_CONCEPT]->(target)
                SET nr=properties(r)
                DELETE r
            ''', org=source.organization_id, old_id=old_id, target_id=target_id)
            driver.execute_query('''
                MATCH (old:CuratedConcept {organization_id:$org, concept_id:$old_id})-[r:CURATED_RELATION]->(old)
                DELETE r
            ''', org=source.organization_id, old_id=old_id)
            driver.execute_query('''
                MATCH (old:CuratedConcept {organization_id:$org, concept_id:$old_id})-[r:CURATED_RELATION]->(other)
                MATCH (target:CuratedConcept {organization_id:$org, concept_id:$target_id})
                WHERE other <> target
                CREATE (target)-[nr:CURATED_RELATION]->(other)
                SET nr=properties(r)
                DELETE r
            ''', org=source.organization_id, old_id=old_id, target_id=target_id)
            driver.execute_query('''
                MATCH (other)-[r:CURATED_RELATION]->(old:CuratedConcept {organization_id:$org, concept_id:$old_id})
                MATCH (target:CuratedConcept {organization_id:$org, concept_id:$target_id})
                WHERE other <> target
                CREATE (other)-[nr:CURATED_RELATION]->(target)
                SET nr=properties(r)
                DELETE r
            ''', org=source.organization_id, old_id=old_id, target_id=target_id)
            driver.execute_query('''
                MATCH (old:CuratedConcept {organization_id:$org, concept_id:$old_id})
                DETACH DELETE old
            ''', org=source.organization_id, old_id=old_id)
    except Exception:
        raise HTTPException(502, 'Merge recorded; graph update failed. Retry the same request.') from None
    return {'data': {'alias': source.name, 'canonical': target.name, 'merged': True}}


@router.get('/concepts/approved', dependencies=[Depends(reviewer)])
def approved_concepts(q: str = '', identity: dict = Depends(actor), db: Session = Depends(db_session)):
    if len(q) > 120:
        raise HTTPException(422, 'Query is too long.')
    query = select(CuratedConcept).where(CuratedConcept.organization_id == identity['organization'],
        CuratedConcept.status == 'approved', CuratedConcept.merged_into_id.is_(None))
    if q.strip():
        query = query.where(CuratedConcept.name.ilike('%' + q.strip().replace('%', '\\%').replace('_', '\\_') + '%'))
    rows = db.scalars(query.order_by(CuratedConcept.name, CuratedConcept.created_at).limit(500)).all()
    unique = {}
    for row in rows:
        unique.setdefault(row.name.casefold(), record(row))
    return {'data': list(unique.values())[:100]}
