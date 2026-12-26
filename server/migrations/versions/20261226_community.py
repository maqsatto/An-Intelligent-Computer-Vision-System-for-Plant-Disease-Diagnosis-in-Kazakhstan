"""community messages"""

import sqlalchemy as sa
from alembic import op

revision = "20261226_community"
down_revision = "20261129_kz_crops"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "community_messages",
        sa.Column("id", sa.Uuid(as_uuid=False), primary_key=True),
        sa.Column("community_id", sa.String(32), nullable=False),
        sa.Column("author_id", sa.Uuid(as_uuid=False), nullable=False),
        sa.Column("author_name", sa.String(80), nullable=False),
        sa.Column("text", sa.String(1000), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_community_messages_community_id", "community_messages", ["community_id"])


def downgrade():
    op.drop_table("community_messages")
