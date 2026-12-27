"""consultant chat history"""

import sqlalchemy as sa
from alembic import op

revision = "20261227_consult"
down_revision = "20261226_community"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "consult_messages",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("assessment_id", sa.Uuid(as_uuid=False), nullable=False),
        sa.Column("role", sa.String(16), nullable=False),
        sa.Column("text", sa.Text(), nullable=False),
    )
    op.create_index("ix_consult_messages_assessment_id", "consult_messages", ["assessment_id"])


def downgrade():
    op.drop_table("consult_messages")
