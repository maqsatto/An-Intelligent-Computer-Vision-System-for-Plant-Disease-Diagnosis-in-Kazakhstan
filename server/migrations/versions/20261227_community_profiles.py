"""community profiles and shared photos"""

import sqlalchemy as sa
from alembic import op

revision = "20261227_profiles"
down_revision = "20261226_community"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "community_profiles",
        sa.Column("user_id", sa.Uuid(as_uuid=False), primary_key=True),
        sa.Column("name", sa.String(80), nullable=False),
        sa.Column("city", sa.String(80), nullable=False),
        sa.Column("crops", sa.String(200), nullable=False),
        sa.Column("about", sa.String(500), nullable=False),
    )
    for name, kind in [
        ("photo_key", sa.String(64)),
        ("crop_id", sa.String(64)),
        ("condition_id", sa.String(64)),
        ("probability", sa.Float()),
        ("source", sa.String(16)),
    ]:
        op.add_column("community_messages", sa.Column(name, kind, nullable=True))


def downgrade():
    for name in ["source", "probability", "condition_id", "crop_id", "photo_key"]:
        op.drop_column("community_messages", name)
    op.drop_table("community_profiles")
