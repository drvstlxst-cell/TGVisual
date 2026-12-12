#!/usr/bin/env python3
"""Static validation for TG VISUAL.

This is deliberately honest: it does not compile Swift and cannot replace Xcode or
a signed-device run. It validates repository structure, plist/JSON syntax, the SQLite
schema, obvious placeholder markers, and unsafe files.
"""
from __future__ import annotations

import json
import pathlib
import plistlib
import re
import sqlite3
import sys
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
errors: list[str] = []
warnings: list[str] = []

REQUIRED_FILES = [
    "Package.swift", "README.md", "ARCHITECTURE.md", "BUILD.md", "INSTALLATION.md",
    "SECURITY.md", "TELEGRAM_INTEGRATION.md", "DATABASE.md", "TESTING.md",
    "CHANGELOG.md", "LICENSES.md", "Config/AppConfig.swift", "Config/Info.plist",
    "Config/TDLib.xcconfig", "App/TGVisualApp.swift", "App/RootView.swift",
    "App/DependencyContainer.swift", "App/AppCoordinator.swift", "App/AppState.swift",
    "TGVisual.xcodeproj/project.pbxproj",
    "TGVisual.xcodeproj/xcshareddata/xcschemes/TGVisual.xcscheme",
    "Data/Database/SQLiteDatabase.swift", "Data/Database/Schema.swift",
    "Telegram/TDLibClient.swift", "Telegram/TDLibManager.swift",
    "VisualEngine/VisualRepository.swift", "VisualEngine/VisualOverrideManager.swift",
    "Security/KeychainManager.swift", "Security/EncryptionManager.swift",
    "Scripts/bootstrap.sh", "Scripts/build_tdlib.sh", "Scripts/build_debug.sh",
    "Scripts/build_release.sh", "Scripts/run_tests.sh", "Scripts/export_ipa.sh",
    "Scripts/validate_project.sh",
]

REQUIRED_TABLES = {
    "accounts", "visual_profiles", "visual_gifts", "visual_balances",
    "visual_transactions", "visual_badges", "visual_levels", "visual_overrides",
    "visual_history", "message_archive", "demo_chats", "demo_messages",
    "demo_profiles", "themes", "presets", "media_assets", "app_settings",
}


def check(condition: bool, message: str) -> None:
    if not condition:
        errors.append(message)


def main() -> int:
    print(f"TG VISUAL validation root: {ROOT}")
    for relative in REQUIRED_FILES:
        check((ROOT / relative).is_file(), f"missing required file: {relative}")

    swift_files = sorted(ROOT.rglob("*.swift"))
    print(f"Swift files: {len(swift_files)}")
    for path in swift_files:
        if path.stat().st_size == 0:
            errors.append(f"empty Swift file: {path.relative_to(ROOT)}")
        text = path.read_text(encoding="utf-8", errors="replace")
        if re.search(r"\bTODO\b|\bFIXME\b", text):
            errors.append(f"placeholder TODO/FIXME in {path.relative_to(ROOT)}")
        if "fatalError(\"Not implemented" in text:
            errors.append(f"unimplemented fatalError in {path.relative_to(ROOT)}")

    for path in sorted(ROOT.rglob("*.json")):
        try:
            json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:
            errors.append(f"invalid JSON {path.relative_to(ROOT)}: {exc}")

    for path in sorted(ROOT.rglob("*.plist")):
        try:
            with path.open("rb") as handle:
                plistlib.load(handle)
        except Exception as exc:
            errors.append(f"invalid plist {path.relative_to(ROOT)}: {exc}")

    for path in sorted(ROOT.rglob("*.xcscheme")):
        try:
            ET.parse(path)
        except Exception as exc:
            errors.append(f"invalid scheme {path.relative_to(ROOT)}: {exc}")

    info = plistlib.load((ROOT / "Config/Info.plist").open("rb"))
    check(info.get("TGVisualAPIID") == "$(TGVISUAL_API_ID)", "Info.plist API id must use a build setting")
    check(info.get("TGVisualAPIHash") == "$(TGVISUAL_API_HASH)", "Info.plist API hash must use a build setting")
    check("NSFaceIDUsageDescription" in info, "Info.plist must explain Face ID usage")

    schema_file = ROOT / "Data/Database/Schema.swift"
    schema_text = schema_file.read_text(encoding="utf-8")
    match = re.search(r'public static let initialSchema = """\n(.*?)\n    """', schema_text, re.S)
    if not match:
        errors.append("could not extract SQLite initialSchema")
    else:
        sql = match.group(1)
        connection = sqlite3.connect(":memory:")
        try:
            connection.executescript(sql)
            tables = {row[0] for row in connection.execute(
                "SELECT name FROM sqlite_master WHERE type='table'"
            )}
            for table in sorted(REQUIRED_TABLES):
                check(table in tables, f"missing SQLite table: {table}")
            indexes = {row[0] for row in connection.execute(
                "SELECT name FROM sqlite_master WHERE type='index' AND name NOT LIKE 'sqlite_%'"
            )}
            check(len(indexes) >= 12, f"expected at least 12 indexes, found {len(indexes)}")
            foreign_keys = connection.execute("PRAGMA foreign_key_check;").fetchall()
            check(not foreign_keys, f"foreign key violations: {foreign_keys}")
            auth_schema = connection.execute(
                "SELECT sql FROM sqlite_master WHERE name='accounts'"
            ).fetchone()
            check(auth_schema is not None, "accounts table missing")
            print(f"SQLite tables: {len(tables)}; indexes: {len(indexes)}")
        except Exception as exc:
            errors.append(f"SQLite schema failed: {exc}")
        finally:
            connection.close()

    pbx = (ROOT / "TGVisual.xcodeproj/project.pbxproj").read_text(encoding="utf-8", errors="replace")
    check(pbx.count("{") == pbx.count("}"), "pbxproj braces are unbalanced")
    for target in ("TGVisual", "TGVisualUnitTests", "TGVisualIntegrationTests", "TGVisualUITests"):
        check(f"name = {target};" in pbx, f"pbxproj target missing: {target}")
    check("XCLocalSwiftPackageReference" in pbx, "pbxproj has no local Swift package reference")
    check("PBXFileSystemSynchronizedRootGroup" in pbx, "pbxproj has no synchronized source groups")

    forbidden_suffixes = {".p12", ".mobileprovision", ".cer", ".key", ".pem"}
    for path in ROOT.rglob("*"):
        if path.is_file() and path.suffix.lower() in forbidden_suffixes:
            errors.append(f"signing material must not be committed: {path.relative_to(ROOT)}")

    test_files = list((ROOT / "Tests/UnitTests").glob("*.swift"))
    ui_files = list((ROOT / "Tests/UITests").glob("*.swift"))
    integration_files = list((ROOT / "Tests/IntegrationTests").glob("*.swift"))
    check(len(test_files) >= 5, "expected at least five unit-test files")
    check(len(ui_files) >= 1, "expected UI tests")
    check(len(integration_files) >= 1, "expected integration tests")
    print(f"Tests: unit={len(test_files)} integration={len(integration_files)} ui={len(ui_files)}")

    docs = [ROOT / name for name in ("README.md", "ARCHITECTURE.md", "SECURITY.md", "BUILD.md")]
    for doc in docs:
        if doc.exists() and len(doc.read_text(encoding="utf-8", errors="replace").strip()) < 200:
            warnings.append(f"document looks too short: {doc.name}")

    print(f"Warnings: {len(warnings)}")
    for warning in warnings:
        print(f"  WARN {warning}")
    print(f"Errors: {len(errors)}")
    for error in errors:
        print(f"  ERROR {error}")
    if errors:
        return 1
    print("Static validation passed. This is not an Xcode build, a runtime test, or a signed IPA.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
