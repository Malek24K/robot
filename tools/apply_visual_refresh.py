#!/usr/bin/env python3
"""Apply only the reviewed VIMO visual files, with verified backup and restore.

No dependencies, Flutter commands, or changes to pubspec/native/assets. The
manifest is an integrity/compatibility check, not a cryptographic signature.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import tempfile
import uuid

# Fixed review boundary: a manifest cannot broaden this patch into another feature.
VISUAL_FILES = frozenset({
    'lib/core/presentation/components/pro_components.dart',
    'lib/core/theme/app_colors.dart',
    'lib/core/theme/app_theme.dart',
    'lib/features/focus/presentation/widgets/focus_ring_painter.dart',
    'lib/features/focus/presentation/widgets/focus_session_actions.dart',
    'lib/features/focus/presentation/widgets/focus_session_form.dart',
    'lib/features/focus/presentation/widgets/focus_timer_card.dart',
    'lib/features/home/presentation/screens/home_screen.dart',
    'lib/features/home/presentation/widgets/achievement_panel.dart',
    'lib/features/home/presentation/widgets/home_hero_card.dart',
    'lib/features/home/presentation/widgets/home_quick_actions.dart',
    'lib/features/robot/presentation/screens/robot_screen.dart',
    'lib/features/robot/presentation/widgets/robot_expression_picker.dart',
    'lib/features/robot/presentation/widgets/robot_message_dialog.dart',
    'lib/features/robot/presentation/widgets/robot_preview_card.dart',
    'lib/features/routines/presentation/widgets/routine_card.dart',
    'lib/features/routines/presentation/widgets/routine_time_label.dart',
    'lib/features/routines/presentation/widgets/routines_summary.dart',
    'lib/features/session/presentation/screens/vimo_app.dart',
    'lib/features/session/presentation/widgets/vimo_app_bar.dart',
    'lib/features/session/presentation/widgets/vimo_navigation.dart',
    'lib/features/shop/presentation/screens/shop_screen.dart',
    'lib/features/shop/presentation/widgets/shop_accessory_sheet.dart',
    'lib/features/shop/presentation/widgets/shop_catalog_content.dart',
    'lib/features/shop/presentation/widgets/shop_entry_card.dart',
    'lib/features/shop/presentation/widgets/shop_review_content.dart',
    'lib/features/shop/presentation/widgets/shop_step_header.dart',
    'lib/features/shop/presentation/widgets/shop_ui_components.dart',
})


class RefreshError(RuntimeError):
    pass


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _link(path: Path) -> bool:
    return path.is_symlink() or getattr(path, "is_junction", lambda: False)()


def _no_links(path: Path) -> Path:
    """Reject links/junctions rather than following them into another tree."""
    absolute = Path(os.path.abspath(os.fspath(path)))
    current = Path(absolute.anchor)
    for part in absolute.parts[1:]:
        current = current / part
        if _link(current):
            raise RefreshError(f"Symbolic links/junctions are not allowed: {current}")
    return absolute


def _root(path: Path) -> Path:
    path = _no_links(path)
    if not path.is_dir():
        raise RefreshError(f"Directory does not exist: {path}")
    return path


def _relative(value: object) -> str:
    if not isinstance(value, str) or not value or "\\" in value or ":" in value:
        raise RefreshError("Invalid manifest path")
    path = PurePosixPath(value)
    if (path.is_absolute() or ".." in path.parts or "." in path.parts
            or str(path) != value or not value.startswith("lib/")
            or not value.endswith(".dart") or "\x00" in value):
        raise RefreshError(f"Unsafe manifest path: {value!r}")
    return value


def _file(root: Path, relative: str, *, required: bool = True) -> Path:
    result = _no_links(root / _relative(relative))
    try:
        result.relative_to(root)
    except ValueError as exc:
        raise RefreshError("Path escaped the selected directory") from exc
    if required and not result.is_file():
        raise RefreshError(f"Required file is missing: {result}")
    if result.exists() and not result.is_file():
        raise RefreshError(f"Expected a regular file: {result}")
    return result


def _sha(value: object) -> str:
    if not isinstance(value, str) or not re.fullmatch(r"[0-9a-f]{64}", value):
        raise RefreshError("Invalid SHA-256 in manifest")
    return value


def _json(path: Path) -> dict:
    _no_links(path)
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, ValueError) as exc:
        raise RefreshError(f"Cannot read manifest: {path}") from exc
    if not isinstance(data, dict):
        raise RefreshError("Manifest must be an object")
    return data


def _entries(data: dict, kind: str) -> list[dict]:
    if data.get("schema_version") != 1 or data.get("kind") != kind:
        raise RefreshError("Unsupported manifest format")
    values = data.get("files")
    if not isinstance(values, list) or not values:
        raise RefreshError("Manifest contains no files")
    result, seen = [], set()
    for item in values:
        if not isinstance(item, dict):
            raise RefreshError("Invalid manifest entry")
        relative = _relative(item.get("path"))
        if relative not in VISUAL_FILES:
            raise RefreshError(f"Path is outside this visual-only patch: {relative}")
        identity = relative.casefold()
        if identity in seen:
            raise RefreshError(f"Duplicate manifest path: {relative}")
        seen.add(identity)
        before = _sha(item.get("original_sha256"))
        after = _sha(item.get("updated_sha256"))
        if before == after:
            raise RefreshError(f"Manifest contains an unchanged file: {relative}")
        result.append({"path": relative, "original_sha256": before,
                       "updated_sha256": after})
    if kind == "vimo_visual_refresh" and {e["path"] for e in result} != VISUAL_FILES:
        raise RefreshError("The package manifest must contain exactly the reviewed visual files")
    return result


def _project(path: Path) -> Path:
    project = _root(path)
    pubspec = _no_links(project / "pubspec.yaml")
    if not pubspec.is_file() or not _root(project / "lib").is_dir():
        raise RefreshError("Select the Flutter project folder containing pubspec.yaml and lib")
    return project


def _inside(child: Path, parent: Path) -> bool:
    try:
        child.relative_to(parent)
        return True
    except ValueError:
        return False


def _atomic_write(path: Path, data: bytes) -> None:
    _no_links(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    _no_links(path.parent)
    mode = stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o644
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(
            prefix=".vimo-ui-", suffix=".tmp", dir=path.parent, delete=False
        ) as stream:
            temporary = Path(stream.name)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.chmod(temporary, mode)
        _no_links(path)
        os.replace(temporary, path)
    finally:
        if temporary is not None:
            try:
                temporary.unlink(missing_ok=True)
            except OSError:
                pass


def _save_manifest(path: Path, data: dict) -> None:
    _atomic_write(path, (json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))


def _apply_plan(project: Path, package: Path) -> tuple[list[dict], list[dict]]:
    entries = _entries(_json(package / "visual_manifest.json"), "vimo_visual_refresh")
    plan = []
    # Complete preflight before creating a backup or changing a project file.
    for entry in entries:
        relative = entry["path"]
        payload = _file(package, relative).read_bytes()
        if digest(payload) != entry["updated_sha256"]:
            raise RefreshError(f"Package payload failed its integrity check: {relative}")
        target = _file(project, relative)
        before = target.read_bytes()
        current = digest(before)
        if current not in (entry["original_sha256"], entry["updated_sha256"]):
            raise RefreshError(f"Local changes detected; nothing was applied: {relative}")
        if current != entry["updated_sha256"]:
            plan.append({"entry": entry, "target": target,
                         "before": before, "after": payload})
    return entries, plan


def _commit(plan: list[dict]) -> None:
    written = []
    try:
        for item in plan:
            # Recheck just before replacement so edits since preflight are not lost.
            _no_links(item["target"])
            if item["target"].read_bytes() != item["before"]:
                raise RefreshError(f"File changed during installation: {item['target']}")
            _atomic_write(item["target"], item["after"])
            written.append(item)
    except Exception as exc:
        failures = []
        for item in reversed(written):
            try:
                _no_links(item["target"])
                if item["target"].read_bytes() != item["after"]:
                    raise RefreshError("File changed after installation; automatic rollback refused")
                _atomic_write(item["target"], item["before"])
            except Exception as rollback_error:
                failures.append(f"{item['target']}: {rollback_error}")
        suffix = (" Rollback needs attention: " + "; ".join(failures)) if failures else " Prior writes were rolled back."
        raise RefreshError(f"Installation stopped: {exc}.{suffix}") from exc


def apply(project_path: Path, package_path: Path, *, check: bool = False) -> dict:
    project, package = _project(project_path), _root(package_path)
    entries, plan = _apply_plan(project, package)
    result = {"operation": "check" if check else "apply", "project": str(project),
              "reviewed_files": len(entries), "files_to_change": len(plan),
              "already_current": len(entries) - len(plan), "backup": None}
    if check or not plan:
        return result
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    backup = project.parent / f"{project.name}_VIMO_UI_BACKUP_{timestamp}_{uuid.uuid4().hex[:8]}"
    _no_links(backup)
    if _inside(backup, project):
        raise RefreshError("Backup must be outside the Flutter project")
    backup.mkdir(exist_ok=False)
    metadata = {"schema_version": 1, "kind": "vimo_visual_refresh_backup",
                "created_utc": datetime.now(timezone.utc).isoformat(),
                "project_path": str(project), "state": "prepared",
                "files": [item["entry"] for item in plan]}
    for item in plan:
        target = _file(backup, item["entry"]["path"], required=False)
        _atomic_write(target, item["before"])
    manifest_path = backup / "backup_manifest.json"
    _save_manifest(manifest_path, metadata)
    try:
        _commit(plan)
    except RefreshError as exc:
        metadata["state"] = "interrupted"
        try:
            _save_manifest(manifest_path, metadata)
        except OSError:
            pass
        raise RefreshError(f"{exc} Backup retained at: {backup}") from exc
    metadata["state"] = "applied"
    # The prepared backup is already complete even if its final status cannot
    # be updated (e.g. disk fills now); restore also accepts prepared backups.
    try:
        _save_manifest(manifest_path, metadata)
    except OSError:
        result["note"] = "Files applied. Backup is complete; status remains prepared."
    result["backup"] = str(backup)
    return result


def restore(backup_path: Path, project_path: Path | None = None, *, check: bool = False) -> dict:
    backup = _root(backup_path)
    metadata = _json(backup / "backup_manifest.json")
    entries = _entries(metadata, "vimo_visual_refresh_backup")
    recorded = metadata.get("project_path")
    if not isinstance(recorded, str) or not Path(recorded).is_absolute():
        raise RefreshError("Backup has no valid original project path")
    project = _project(Path(recorded) if project_path is None else project_path)
    if project != _no_links(Path(recorded)):
        raise RefreshError("This backup belongs to a different project")
    if _inside(backup, project):
        raise RefreshError("Backup must be outside the Flutter project")
    plan = []
    for entry in entries:
        relative = entry["path"]
        original = _file(backup, relative).read_bytes()
        if digest(original) != entry["original_sha256"]:
            raise RefreshError(f"Backup integrity check failed: {relative}")
        target = _file(project, relative)
        current = target.read_bytes()
        checksum = digest(current)
        if checksum not in (entry["original_sha256"], entry["updated_sha256"]):
            raise RefreshError(f"Later edits detected; restore refused: {relative}")
        if checksum == entry["updated_sha256"]:
            plan.append({"entry": entry, "target": target,
                         "before": current, "after": original})
    result = {"operation": "restore-check" if check else "restore",
              "project": str(project), "reviewed_files": len(entries),
              "files_to_change": len(plan), "already_restored": len(entries) - len(plan),
              "backup": str(backup)}
    if check or not plan:
        return result
    _commit(plan)
    metadata["state"] = "restored"
    try:
        _save_manifest(backup / "backup_manifest.json", metadata)
    except OSError:
        result["note"] = "Files restored. Backup status could not be updated."
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, help="Flutter folder containing pubspec.yaml")
    parser.add_argument("--restore", type=Path, metavar="BACKUP", help="Restore the selected backup")
    parser.add_argument("--check", action="store_true", help="Verify only; do not write any files")
    args = parser.parse_args(argv)
    if args.restore is None and args.project is None:
        parser.error("--project is required for installation")
    try:
        result = (restore(args.restore, args.project, check=args.check)
                  if args.restore is not None else
                  apply(args.project, Path(__file__).resolve().parent.parent, check=args.check))
    except (RefreshError, OSError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=True, indent=2))
    print("Completed. No Flutter commands were run; native files, assets and pubspec were not modified.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
