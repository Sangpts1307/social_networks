from alembic import op
import sqlalchemy as sa

revision = '20261218_0003'
down_revision = '20261105_0002'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('curated_concepts', sa.Column('evidence', sa.Text()))
    op.create_table('curated_relations',
        sa.Column('id', sa.String(36), primary_key=True),
        sa.Column('organization_id', sa.String(36), nullable=False),
        sa.Column('source_type', sa.String(20), nullable=False),
        sa.Column('source_id', sa.String(36), nullable=False),
        sa.Column('source_hash', sa.String(64), nullable=False),
        sa.Column('from_name', sa.String(200), nullable=False),
        sa.Column('to_name', sa.String(200), nullable=False),
        sa.Column('relation_type', sa.String(32), nullable=False),
        sa.Column('evidence', sa.Text(), nullable=False),
        sa.Column('status', sa.String(20), nullable=False),
        sa.Column('proposed_by', sa.String(36), nullable=False),
        sa.Column('reviewed_by', sa.String(36)),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now()),
        sa.Column('reviewed_at', sa.DateTime(timezone=True)),
        sa.Column('graph_synced_at', sa.DateTime(timezone=True)),
        sa.UniqueConstraint('organization_id', 'source_type', 'source_id', 'from_name', 'to_name', 'relation_type', name='uq_relation_source'))
    op.create_index('ix_relation_source', 'curated_relations', ['organization_id', 'source_type', 'source_id', 'status'])


def downgrade():
    op.drop_index('ix_relation_source', table_name='curated_relations')
    op.drop_table('curated_relations')
    op.drop_column('curated_concepts', 'evidence')
