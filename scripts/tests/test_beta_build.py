"""Exercise archive selection without a signing identity or a real Xcode build."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


@unittest.skipUnless(sys.platform == "darwin", "DMG script requires macOS tools")
class BetaBuildTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.directory = Path(temp.name)
        self.source = self.directory / "feature branch"
        (self.source / "ScreenshotMaxxing.xcodeproj").mkdir(parents=True)
        xcodebuild = self.directory / "xcodebuild"
        xcodebuild.write_text('#!/bin/bash\nprintf "%s\\n" "$@"\nexit 42\n')
        xcodebuild.chmod(0o755)

    def archive(self, source="", build="", expected=42):
        result = subprocess.run(
            [str(ROOT / "scripts/release-dmg.sh")],
            env={
                "PATH": f"{self.directory}:/usr/bin:/bin:/usr/sbin:/sbin",
                "BUILD_DIR": str(self.directory / "build"),
                "DIST_DIR": str(self.directory / "dist"),
                "BETA_SOURCE": str(source),
                "BETA_BUILD": build,
                "ARCHIVE_CODE_SIGN_IDENTITY": "Developer ID Application",
            },
            text=True,
            capture_output=True,
        )
        self.assertEqual(result.returncode, expected, result.stderr)
        return result.stdout.splitlines()

    def test_beta_uses_selected_source_and_isolated_identity(self):
        args = self.archive(self.source, "73")
        self.assertIn(str(self.source / "ScreenshotMaxxing.xcodeproj"), args)
        self.assertIn("PRODUCT_NAME=ScreenshotMaxxing Beta", args)
        self.assertIn("INFOPLIST_KEY_CFBundleDisplayName=ScreenshotMaxxing Beta", args)
        self.assertIn("PRODUCT_BUNDLE_IDENTIFIER=com.benmkramer.ScreenshotMaxxing.beta", args)
        self.assertIn("CURRENT_PROJECT_VERSION=73", args)
        self.assertIn("CODE_SIGN_IDENTITY=Developer ID Application", args)

    def test_stable_keeps_project_settings(self):
        args = self.archive()
        self.assertIn(str(ROOT / "ScreenshotMaxxing.xcodeproj"), args)
        for key in ("PRODUCT_", "INFOPLIST_KEY_", "CURRENT_PROJECT_VERSION="):
            self.assertFalse(any(arg.startswith(key) for arg in args))

    def test_partial_or_invalid_inputs_fail_before_archive(self):
        for source, build in [(self.source, ""), ("", "73"), (self.source, "bad"), (self.directory, "73")]:
            with self.subTest(source=source, build=build):
                self.archive(source, build, expected=1)
