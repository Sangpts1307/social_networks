from alembic import op
import sqlalchemy as sa

revision = '20261219_0006'
down_revision = '20261219_0005'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('curated_concepts', sa.Column('merged_into_id', sa.String(36)))
    op.create_table('concept_aliases',
        sa.Column('id', sa.String(36), primary_key=True),
        sa.Column('organization_id', sa.String(36), nullable=False),
        sa.Column('alias_key', sa.String(200), nullable=False),
        sa.Column('alias_name', sa.String(200), nullable=False),
        sa.Column('target_concept_id', sa.String(36), nullable=False),
        sa.Column('target_name', sa.String(200), nullable=False),
        sa.Column('merged_by', sa.String(36), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now()),
        sa.UniqueConstraint('organization_id', 'alias_key', name='uq_concept_alias'))


def downgrade():
    op.drop_table('concept_aliases')
    op.drop_column('curated_concepts', 'merged_into_id')
