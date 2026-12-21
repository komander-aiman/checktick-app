"""Entry point for gunicorn on Render:  gunicorn wsgi:app"""
from app import _production_app

app = _production_app()
