#!/usr/bin/env python3
"""Evidence must preserve multiline mappings without collecting other environment data."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("capabilities", ROOT / "portmaster/minecraftbedrock/minecraftbedrock/capability_report.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class CapabilityTests(unittest.TestCase):
    @unittest.skipUnless(Path("/proc/self/environ").exists(), "requires Linux procfs")
    def test_consumer_environment_preserves_mapping_and_excludes_secrets(self):
        mapping = "first,pad,a:b0,\nsecond,pad,field=with_equals,b:b1,"
        environment = dict(os.environ, SDL_GAMECONTROLLERCONFIG=mapping, PRIVATE_PASSWORD="do-not-collect")
        child = subprocess.Popen([sys.executable, "-c", "import time; print('ready',flush=True); time.sleep(20)"],
                                 env=environment, stdout=subprocess.PIPE, text=True)
        try:
            self.assertEqual(child.stdout.readline().strip(), "ready")
            context = MODULE.input_context(child.pid)
            self.assertEqual(context["mapping"], mapping)
            self.assertEqual(context["mapping_sha256"], hashlib.sha256(mapping.encode()).hexdigest())
            self.assertNotIn("do-not-collect", json.dumps(context))
            self.assertNotIn("PRIVATE_PASSWORD", json.dumps(context))
        finally:
            child.terminate()
            child.wait(timeout=5)
            child.stdout.close()

    def test_manifest_is_bound_to_installed_binary_and_is_not_gameplay_proof(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            binary = directory / "bin/mcpelauncher-client"
            binary.parent.mkdir()
            binary.write_bytes(b"built-client")
            manifest = {"sha256": hashlib.sha256(binary.read_bytes()).hexdigest(), "evidence": "built"}
            binary.with_name(binary.name + ".buildinfo.json").write_text(json.dumps(manifest))
            data = MODULE.report(directory)
            self.assertTrue(data["clients"]["arm64"]["build_hash_matches"])
            self.assertEqual(data["evidence"], "inventory")
            binary.write_bytes(b"changed-client")
            self.assertFalse(MODULE.report(directory)["clients"]["arm64"]["build_hash_matches"])


if __name__ == "__main__":
    unittest.main()
