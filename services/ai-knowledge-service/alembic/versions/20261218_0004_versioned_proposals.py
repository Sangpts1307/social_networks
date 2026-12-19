from alembic import op

revision = '20261218_0004'
down_revision = '20261218_0003'
branch_labels = None
depends_on = None


def upgrade():
    op.drop_constraint('uq_concept_source_name', 'curated_concepts', type_='unique')
    op.create_unique_constraint('uq_concept_source_name', 'curated_concepts', ['organization_id','source_type','source_id','source_hash','name'])
    op.drop_constraint('uq_relation_source', 'curated_relations', type_='unique')
    op.create_unique_constraint('uq_relation_source', 'curated_relations', ['organization_id','source_type','source_id','source_hash','from_name','to_name','relation_type'])


def downgrade():
    op.drop_constraint('uq_concept_source_name', 'curated_concepts', type_='unique')
    op.create_unique_constraint('uq_concept_source_name', 'curated_concepts', ['organization_id','source_type','source_id','name'])
    op.drop_constraint('uq_relation_source', 'curated_relations', type_='unique')
    op.create_unique_constraint('uq_relation_source', 'curated_relations', ['organization_id','source_type','source_id','from_name','to_name','relation_type'])
