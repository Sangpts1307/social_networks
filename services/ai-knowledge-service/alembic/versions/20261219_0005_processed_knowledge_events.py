from alembic import op
import sqlalchemy as sa

revision = '20261219_0005'
down_revision = '20261218_0004'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table('processed_knowledge_events',
        sa.Column('id', sa.String(36), primary_key=True),
        sa.Column('source_id', sa.String(36), nullable=False),
        sa.Column('event_type', sa.String(120), nullable=False),
        sa.Column('processed_at', sa.DateTime(timezone=True), server_default=sa.func.now()))
    op.create_index('ix_processed_knowledge_source', 'processed_knowledge_events', ['source_id'])


def downgrade():
    op.drop_index('ix_processed_knowledge_source', table_name='processed_knowledge_events')
    op.drop_table('processed_knowledge_events')
