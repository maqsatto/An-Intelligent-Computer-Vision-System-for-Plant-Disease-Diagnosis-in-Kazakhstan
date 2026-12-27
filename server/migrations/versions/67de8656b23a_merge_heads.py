"""merge heads

Revision ID: 67de8656b23a
Revises: 20261227_consult, 20261228_replies
"""
from alembic import op
import sqlalchemy as sa

revision = '67de8656b23a'
down_revision = ('20261227_consult', '20261228_replies')
branch_labels = None
depends_on = None

def upgrade():
    pass

def downgrade():
    pass
