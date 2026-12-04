#!/usr/bin/env python3
"""Activate a verified port package, or recover its interrupted activation."""

import argparse
import fcntl
import filecmp
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import tempfile


MUTABLE = ("config", "runtime", "logs", "fmod")
SHARED = ("apk", "versions", "profiles", "backups")
HORIZON_MUTABLE = (
    "config", "logs", "crash-reports",
    "options.txt", "horizon-graphics.txt", "horizon-extras.txt",
    "horizon-controller.txt", "horizon-mods.txt", "horizon-player.txt", "launch.env",
)
HORIZON_HEAVY_DIRS = ("resources", "saves", "resourcepacks", ".horizon-cache")


def sibling(path, suffix):
    return path.with_name(f".{path.name}.{suffix}")


def mountpoints():
    # mountinfo escapes spaces and other whitespace, including on exFAT.
    with open("/proc/self/mountinfo", encoding="utf-8", errors="surrogateescape") as table:
        return [Path(re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), line.split()[4]))
                for line in table]


def refuse_mounts(*roots):
    for mounted in mountpoints():
        if any(mounted == root or root in mounted.parents for root in roots):
            raise OSError(f"A filesystem is still mounted at {mounted}")


def transfer_entry(source, entry, *, mode=None, link=None):
    # ROM entrypoints and payloads can be on different filesystems. Prepare
    # the file alongside its destination so the final rename is atomic.
    scratch = sibling(entry, "update-entry")
    scratch.unlink(missing_ok=True)
    if link is None:
        shutil.copy2(source, scratch, follow_symlinks=False)
        if mode is not None and stat.S_IMODE(scratch.stat().st_mode) != mode:
            scratch.chmod(mode)
    else:
        scratch.symlink_to(link)
    os.replace(scratch, entry)


def entry_matches(backup, entry, mode, link):
    if link is not None:
        return entry.is_symlink() and os.readlink(entry) == link
    return (not entry.is_symlink() and entry.is_file() and stat.S_IMODE(entry.stat().st_mode) == mode
            and filecmp.cmp(backup, entry, shallow=False))


def retire(pending):
    refuse_mounts(pending)
    # Remove the journal from discovery atomically. A crash during garbage
    # collection must not look like an interrupted, uncommitted update.
    discarded = Path(tempfile.mkdtemp(prefix=f"{pending.name}-discard-", dir=pending.parent))
    pending.rename(discarded / "finished")
    os.sync()
    shutil.rmtree(discarded)


def finalize(target, pending):
    previous = pending / "previous-payload"
    rollback = sibling(target, "rollback")
    if previous.is_dir():
        refuse_mounts(rollback, pending)
        if os.path.lexists(rollback):
            rollback.rename(pending / "older-rollback")
            os.sync()
        previous.rename(rollback)
        os.sync()
    retire(pending)


def recover(target):
    pending = sibling(target, "update-pending")
    if not pending.is_dir():
        return
    if (pending / "committed.json").is_file():
        finalize(target, pending)
        print(f"Completed the previous update of {target.name}.", file=sys.stderr)
        return

    state = json.loads((pending / "pending.json").read_text(encoding="utf-8"))
    entry = Path(state["entry"])
    previous = pending / "previous-payload"
    refuse_mounts(target, pending)
    if previous.is_dir() or not state["had_payload"]:
        if state.get("mutable_set") == "horizon" and previous.is_dir() and target.is_dir():
            for dname in HORIZON_HEAVY_DIRS:
                cur_d = target / dname
                prev_d = previous / dname
                if cur_d.exists() and not prev_d.exists():
                    cur_d.rename(prev_d)
            os.sync()
        if target.exists():
            target.rename(pending / "rejected-payload")
            os.sync()
        if state["had_payload"]:
            previous.rename(target)
            os.sync()
    elif not target.is_dir():
        raise OSError(f"Cannot find the previous payload for {target.name}")

    if state["had_entry"]:
        backup = pending / "previous-entry"
        if not entry_matches(backup, entry, state["entry_mode"], state["entry_link"]):
            transfer_entry(backup, entry, mode=state["entry_mode"], link=state["entry_link"])
    else:
        entry.unlink(missing_ok=True)
    sibling(entry, "update-entry").unlink(missing_ok=True)
    os.sync()
    retire(pending)
    print(f"Restored {target.name} after an interrupted update.", file=sys.stderr)


def preserve_state(target, payload, mutable_set="bedrock"):
    if mutable_set == "horizon":
        for name in HORIZON_MUTABLE:
            original = target / name
            if not original.exists():
                continue
            dest = payload / name
            if original.is_dir():
                shutil.copytree(original, dest, symlinks=True, dirs_exist_ok=True)
            else:
                shutil.copy2(original, dest, follow_symlinks=False)
        return
    for name in MUTABLE:
        original = target / name
        if original.exists():
            shutil.copytree(original, payload / name, symlinks=True, dirs_exist_ok=True)
    for name in SHARED:
        original = target / name
        staged = payload / name
        if not original.is_symlink():
            continue
        if staged.is_dir() and not any(staged.iterdir()):
            staged.rmdir()
        if os.path.lexists(staged):
            raise OSError(f"The update package occupies the shared path {name}")
        staged.symlink_to(os.readlink(original), target_is_directory=True)


def install(target, entry, payload, new_entry, channel, workspace, mutable_set="bedrock"):
    pending = sibling(target, "update-pending")
    if os.path.lexists(pending):
        raise OSError(f"An update still needs recovery at {pending}")
    if os.path.lexists(target) and (target.is_symlink() or not target.is_dir()):
        raise OSError(f"Expected a payload directory at {target}")
    refuse_mounts(target, sibling(target, "rollback"))
    preserve_state(target, payload, mutable_set=mutable_set)
    config = payload / "config"
    config.mkdir(exist_ok=True)
    channel_file = config / "update_channel"
    channel_file.unlink(missing_ok=True)
    channel_file.write_text(channel + "\n", encoding="utf-8")
    for script in (*payload.glob("*.sh"), new_entry):
        if not script.is_symlink():
            mode = script.stat().st_mode
            if not mode & stat.S_IXUSR:
                script.chmod(mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    # The scratch directory and payload share a filesystem with the target.
    # Publish the recovery program, backups and intent before any live rename.
    staging = workspace / "transaction"
    staging.mkdir()
    had_entry = os.path.lexists(entry)
    entry_mode = None
    entry_link = None
    if entry.is_symlink():
        # A split-layout entry may live on a filesystem that supports
        # symlinks, while the journal itself is on exFAT.
        entry_link = os.readlink(entry)
    elif had_entry:
        entry_mode = stat.S_IMODE(entry.stat().st_mode)
        shutil.copy2(entry, staging / "previous-entry", follow_symlinks=False)
    shutil.copyfile(__file__, staging / "recover.py")
    (staging / "pending.json").write_text(json.dumps({
        "entry": str(entry), "had_entry": had_entry, "had_payload": target.is_dir(),
        "entry_mode": entry_mode, "entry_link": entry_link, "mutable_set": mutable_set,
    }), encoding="utf-8")
    os.sync()
    staging.rename(pending)
    os.sync()

    try:
        if target.is_dir():
            target.rename(pending / "previous-payload")
            os.sync()
        payload.rename(target)
        if mutable_set == "horizon" and (pending / "previous-payload").is_dir():
            prev = pending / "previous-payload"
            for dname in HORIZON_HEAVY_DIRS:
                src_d = prev / dname
                dst_d = target / dname
                if src_d.exists() and not dst_d.exists():
                    src_d.rename(dst_d)
        transfer_entry(new_entry, entry)
        os.sync()
        (pending / "pending.json").rename(pending / "committed.json")
        os.sync()
        finalize(target, pending)
    except OSError:
        recover(target)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    for action in ("recover", "run", "install"):
        command = actions.add_parser(action)
        command.add_argument("target", type=Path)
        if action == "run":
            command.add_argument("updater", type=Path)
        if action == "install":
            command.add_argument("entry", type=Path)
            command.add_argument("payload", type=Path)
            command.add_argument("new_entry", type=Path)
            command.add_argument("channel", choices=("stable", "testing"))
            command.add_argument("workspace", type=Path)
            command.add_argument("--mutable-set", choices=("bedrock", "horizon"), default="bedrock")
    args = parser.parse_args()
    target = args.target.parent.resolve() / args.target.name
    try:
        if args.action == "install":
            # The updater shell inherits the lock from the 'run' action.
            entry = args.entry.parent.resolve(strict=True) / args.entry.name
            install(target, entry, args.payload.resolve(strict=True), args.new_entry, args.channel,
                    args.workspace, mutable_set=args.mutable_set)
            return 0
        with sibling(target, "update-lock").open("a") as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise OSError(f"An update is already running for {target.name}") from None
            recover(target)
            if args.action == "run":
                os.set_inheritable(lock.fileno(), True)
                os.execv("/bin/bash", ["bash", str(args.updater), "--locked"])
    except (OSError, ValueError, KeyError) as exc:
        print(f"Port update: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
