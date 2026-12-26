"""replies in community chats"""

import sqlalchemy as sa
from alembic import op

revision = "20261228_replies"
down_revision = "20261227_profiles"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("community_messages", sa.Column("reply_to", sa.Uuid(as_uuid=False), nullable=True))


def downgrade():
    op.drop_column("community_messages", "reply_to")
