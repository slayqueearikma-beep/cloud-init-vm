import importlib.util
import os
import pathlib
import sys
import types
from unittest.mock import MagicMock

import pytest

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent


def _ensure_optional_stubs() -> None:
    for mod_name in ("psycopg", "azure", "azure.identity", "azure.storage", "azure.storage.blob"):
        if mod_name in sys.modules:
            continue
        try:
            if importlib.util.find_spec(mod_name) is not None:
                continue
        except (ModuleNotFoundError, ValueError):
            pass
        stub = types.ModuleType(mod_name)
        stub.__path__ = []
        if mod_name == "psycopg":
            stub.connect = MagicMock()
        if mod_name == "azure.identity":
            stub.ManagedIdentityCredential = MagicMock()
        if mod_name == "azure.storage.blob":
            stub.BlobServiceClient = MagicMock()
        sys.modules[mod_name] = stub


def load_app(rel_path: str, profile: str):
    _ensure_optional_stubs()
    os.environ["VULN_PROFILE"] = profile
    os.environ["JWT_SECRET"] = "weak-dev-jwt-secret" if profile == "weak" else "HardenedTestSecretKey1234567890!"
    full_path = REPO_ROOT / rel_path
    spec = importlib.util.spec_from_file_location(f"mod_{profile}_{full_path.parent.parent.name}", full_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.fixture(scope="session")
def repo_root() -> pathlib.Path:
    return REPO_ROOT
