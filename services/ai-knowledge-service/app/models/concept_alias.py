from sqlalchemy import DateTime, String, UniqueConstraint, func
from sqlalchemy.orm import Mapped, mapped_column
from app.models.base import Base


class ConceptAlias(Base):
    __tablename__ = 'concept_aliases'
    __table_args__ = (UniqueConstraint('organization_id', 'alias_key', name='uq_concept_alias'),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    organization_id: Mapped[str] = mapped_column(String(36), nullable=False)
    alias_key: Mapped[str] = mapped_column(String(200), nullable=False)
    alias_name: Mapped[str] = mapped_column(String(200), nullable=False)
    target_concept_id: Mapped[str] = mapped_column(String(36), nullable=False)
    target_name: Mapped[str] = mapped_column(String(200), nullable=False)
    merged_by: Mapped[str] = mapped_column(String(36), nullable=False)
    created_at: Mapped[object] = mapped_column(DateTime(timezone=True), server_default=func.now())
