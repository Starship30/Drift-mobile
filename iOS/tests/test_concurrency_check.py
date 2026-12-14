import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class ConcurrencyCheckTests(unittest.TestCase):
    def test_dependency_gate(self):
        bash = shutil.which("bash")
        if bash is None and os.name == "nt":
            bash = r"C:\Program Files\Git\bin\bash.exe"
        self.assertTrue(bash and Path(bash).is_file(), "bash is required")
        script = Path(__file__).resolve().parents[1] / "scripts/check-no-concurrency.sh"
        with tempfile.TemporaryDirectory() as directory:
            stubs = {
                "otool": '#!/bin/bash\nexit_code=${TEST_TOOL_FAILURE:-0}\n[ "$exit_code" = 0 ] || exit "$exit_code"\nprintf "%s\\n" "$TEST_LIBRARIES"\n',
                "xcrun": '#!/bin/bash\ncase "$1" in\nnm) printf "%s\\n" "$TEST_IMPORTS" ;;\nswift-demangle) cat ;;\n*) exit 2 ;;\nesac\n',
            }
            for name, content in stubs.items():
                path = Path(directory) / name
                with path.open("w", encoding="utf-8", newline="\n") as handle:
                    handle.write(content)
                path.chmod(0o755)
            env = dict(os.environ, PATH=directory + os.pathsep + os.environ["PATH"])
            cases = [
                ("GCD only", "/usr/lib/libSystem.B.dylib", "_dispatch_async", "0", 0),
                ("weak runtime link", "@rpath/libswift_Concurrency.dylib", "", "0", 1),
                ("actor metadata", "", "type metadata accessor for Swift.MainActor", "0", 1),
                ("runtime entry point", "", "_swift_task_isCurrentExecutor", "0", 1),
                ("inspection failure", "", "", "5", 5),
            ]
            for name, libraries, imports, failure, expected in cases:
                with self.subTest(name=name):
                    env.update(TEST_LIBRARIES=libraries, TEST_IMPORTS=imports, TEST_TOOL_FAILURE=failure)
                    result = subprocess.run(
                        [bash, str(script), "App With Spaces"],
                        env=env, capture_output=True, text=True,
                    )
                    self.assertEqual(result.returncode, expected, result.stderr)


if __name__ == "__main__":
    unittest.main()
