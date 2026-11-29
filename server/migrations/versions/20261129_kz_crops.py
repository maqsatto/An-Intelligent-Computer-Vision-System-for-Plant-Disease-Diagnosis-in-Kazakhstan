"""Extend observation crops for the KZ agrosector model.

Revision ID: 20261129_kz_crops
Revises: 20261115_accounts
"""

from alembic import op

revision = "20261129_kz_crops"
down_revision = "20261115_accounts"
branch_labels = None
depends_on = None

NEW_CROPS = "('auto','wheat','sunflower','maize','potato','tomato','cucumber','apple','grape')"
OLD_CROPS = "('wheat','potato','tomato','maize')"


def upgrade():
    op.drop_constraint("observations_crop_id_check", "observations", type_="check")
    op.create_check_constraint("observations_crop_id_check", "observations", f"crop_id in {NEW_CROPS}")


def downgrade():
    op.drop_constraint("observations_crop_id_check", "observations", type_="check")
    op.create_check_constraint("observations_crop_id_check", "observations", f"crop_id in {OLD_CROPS}")
