import importlib.util
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location("summary", Path(__file__).resolve().parents[1] /
    "portmaster/minecraftbedrock/minecraftbedrock/frame_summary.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class FrameSummaryTests(unittest.TestCase):
    def test_warmup_invalid_rows_and_tail_latency(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "frames.csv"
            path.write_text("frame,elapsed_us,frame_us,maxrss_kb\n0,0,0,10\n1,1000000,20000,20\n"
                            "2,2000000,40000,25\n3,nan,1,99\n4,3000000,-20,25\n")
            data = MODULE.summarize(path, warmup=1)
            self.assertEqual(data["frames"], 2)
            self.assertAlmostEqual(data["mean_fps"], 1000 / 30)
            self.assertEqual(data["p50_ms"], 20)
            self.assertEqual(data["p95_ms"], 40)
            self.assertEqual(data["maxrss_kb"], 25)


if __name__ == "__main__":
    unittest.main()
