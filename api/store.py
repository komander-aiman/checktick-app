"""Data access for the Check&Tick API.

The API only needs three operations on Firebase Realtime Database: read a
path, write a path, and multi-path update. Both stores below implement the
same tiny interface, so the routes are tested against MemoryStore and run in
production against FirebaseStore.
"""
from __future__ import annotations

import copy
import json
import os


class MemoryStore:
    """In-memory stand-in for Realtime Database (used by the tests)."""

    def __init__(self, data: dict | None = None):
        self.data = copy.deepcopy(data) if data else {}

    @staticmethod
    def _parts(path: str) -> list[str]:
        return [p for p in path.strip("/").split("/") if p]

    def get(self, path: str):
        node = self.data
        for part in self._parts(path):
            if not isinstance(node, dict) or part not in node:
                return None
            node = node[part]
        return copy.deepcopy(node)

    def set(self, path: str, value) -> None:
        parts = self._parts(path)
        node = self.data
        for part in parts[:-1]:
            node = node.setdefault(part, {})
        if value is None:
            node.pop(parts[-1], None)
        else:
            node[parts[-1]] = copy.deepcopy(value)

    def update(self, values: dict) -> None:
        """Multi-path update, like ref('/').update({...})."""
        for path, value in values.items():
            self.set(path, value)


class FirebaseStore:
    """Realtime Database through the Firebase Admin SDK.

    The Admin SDK bypasses security rules, which is why the rules can deny
    clients any write to sessions and attendance: only this API writes them.
    """

    def __init__(self):
        import firebase_admin
        from firebase_admin import credentials, db

        if not firebase_admin._apps:
            raw = os.environ.get("FIREBASE_SERVICE_ACCOUNT")
            if raw:
                # On Render, paste the whole service-account JSON into this env var.
                cred = credentials.Certificate(json.loads(raw))
            else:
                cred = credentials.Certificate(
                    os.environ.get("GOOGLE_APPLICATION_CREDENTIALS", "serviceAccountKey.json")
                )
            firebase_admin.initialize_app(cred, {"databaseURL": os.environ["FIREBASE_DATABASE_URL"]})
        self._db = db

    def get(self, path: str):
        return self._db.reference(path).get()

    def set(self, path: str, value) -> None:
        self._db.reference(path).set(value)

    def update(self, values: dict) -> None:
        self._db.reference("/").update(values)


def firebase_token_verifier(id_token: str) -> str:
    """Returns the uid of a valid Firebase ID token, raises otherwise."""
    from firebase_admin import auth

    return auth.verify_id_token(id_token)["uid"]
