from sqlalchemy import DateTime, Index, String, Text, UniqueConstraint, func
from sqlalchemy.orm import Mapped, mapped_column
from app.models.base import Base


class CuratedRelation(Base):
    __tablename__ = 'curated_relations'
    __table_args__ = (UniqueConstraint('organization_id', 'source_type', 'source_id', 'source_hash', 'from_name', 'to_name', 'relation_type', name='uq_relation_source'),
                      Index('ix_relation_source', 'organization_id', 'source_type', 'source_id', 'status'))
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    organization_id: Mapped[str] = mapped_column(String(36), nullable=False)
    source_type: Mapped[str] = mapped_column(String(20), nullable=False)
    source_id: Mapped[str] = mapped_column(String(36), nullable=False)
    source_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    from_name: Mapped[str] = mapped_column(String(200), nullable=False)
    to_name: Mapped[str] = mapped_column(String(200), nullable=False)
    relation_type: Mapped[str] = mapped_column(String(32), nullable=False)
    evidence: Mapped[str] = mapped_column(Text, nullable=False)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default='pending')
    proposed_by: Mapped[str] = mapped_column(String(36), nullable=False)
    reviewed_by: Mapped[str | None] = mapped_column(String(36))
    created_at: Mapped[object] = mapped_column(DateTime(timezone=True), server_default=func.now())
    reviewed_at: Mapped[object | None] = mapped_column(DateTime(timezone=True))
    graph_synced_at: Mapped[object | None] = mapped_column(DateTime(timezone=True))
