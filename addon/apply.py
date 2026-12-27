#!/usr/bin/env python3
"""Adds the Criterion logo to a fresh copy of Moonfin's source.

usage: apply.py <moonfin source folder> <owner/repo that publishes the builds>

Every change looks for an exact spot in Moonfin's code. If Moonfin has moved
one, this stops with its name and nothing is built or published.
"""
import os
import pathlib
import re
import shutil
import sys

src, repo = pathlib.Path(sys.argv[1]), sys.argv[2]
here = pathlib.Path(__file__).parent


def change(path, what, find, put):
    file = src / path
    if not file.is_file():
        sys.exit(f"STOP: {what}: {path} is gone from Moonfin")
    text = file.read_text(encoding="utf-8")
    if text.count(find) != 1:
        sys.exit(f"STOP: {what}: expected one match in {path}, found {text.count(find)}")
    file.write_text(text.replace(find, put), encoding="utf-8")
    print("ok:", what)


# The add-on's own files.
shutil.copytree(here / "lib", src / "lib/criterion", dirs_exist_ok=True)
shutil.copytree(here / "test", src / "test/criterion", dirs_exist_ok=True)
native = src / "android/app/src/main/kotlin/org/moonfin/androidtv"
if not native.is_dir():
    sys.exit("STOP: Moonfin's Android code has moved")
shutil.copy(here / "android/CriterionInstaller.kt", native)

# 1. The logo, to the right of the ratings on every movie page layout.
ratings = "lib/ui/widgets/rating_display.dart"
text = (src / ratings).read_text(encoding="utf-8") if (src / ratings).is_file() else ""
found = re.search(r"  static Widget\? forDetailScreen\(\{(.*?)\n  \}\) \{\n", text, re.S)
if not found:
    sys.exit("STOP: ratings row: forDetailScreen has changed")
names = re.findall(r"(\w+)(?:\s*=[^,\n]+)?,\s*(?=\n|$)", found.group(1))
if "item" not in names:
    sys.exit("STOP: ratings row: forDetailScreen no longer takes the item")
wrapper = (
    "  static Widget? forDetailScreen({" + found.group(1) + "\n  }) => withCriterionMark(\n    item,\n    _moonfinDetailRatings(\n"
    + "".join(f"      {n}: {n},\n" for n in names) + "    ),\n  );\n\n"
)
change(ratings, "logo beside the ratings", found.group(0), wrapper + found.group(0).replace("forDetailScreen", "_moonfinDetailRatings"))
change(ratings, "logo import", "import 'package:moonfin_design/moonfin_design.dart';\n",
       "import 'package:moonfin_design/moonfin_design.dart';\n\nimport '../../criterion/criterion_mark.dart';\n")

# The cover, beside the title on the Modern page. This part of Moonfin changes
# more often, so a new version still gets built without it if it has moved.
modern = "lib/ui/screens/detail/modern/modern_detail_content.dart"
cover = [
    ("cover beside the title", "        if (!hideTitleAndLogo) ...[\n          if (_seasonLogoHeading(",
     "        if (!hideTitleAndLogo)\n          withCriterionCover(item, landscape: _landscape, children: [\n          if (_seasonLogoHeading("),
    ("cover beside the ratings", "            ratingsRow,\n          ],\n          const SizedBox(height: 6),\n        ],\n        if (tagline.isNotEmpty)",
     "            ratingsRow,\n          ],\n          const SizedBox(height: 6),\n        ]),\n        if (tagline.isNotEmpty)"),
    ("cover import", "import '../detail_logo.dart';\n", "import '../detail_logo.dart';\nimport '../../../../criterion/criterion_mark.dart';\n"),
]
text = (src / modern).read_text(encoding="utf-8") if (src / modern).is_file() else ""
if all(text.count(find) == 1 for _, find, _ in cover):
    for what, find, put in cover:
        change(modern, what, find, put)
else:
    print("::warning::The cover on the movie page was left out: Moonfin has rearranged that page.")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            out.write("skipped=The cover on the movie page is missing from this version because Moonfin rearranged that page.\n")

# 2. Plain title artwork, so the logo is not on the page twice.
api = "packages/server_jellyfin/lib/src/api/jellyfin_image_api.dart"
text = (src / api).read_text(encoding="utf-8") if (src / api).is_file() else ""
found = re.search(r"  String getLogoImageUrl\(.*?_buildQuery\(\{\n", text, re.S)
if not found:
    sys.exit("STOP: title artwork: getLogoImageUrl has changed")
change(api, "plain title artwork", found.group(0), found.group(0) + "      'plainTitle': '1',\n")

# 3. Updates come from this repository and install from inside the app.
service = "lib/data/services/app_update_service.dart"
change(service, "update address", "'/repos/Moonfin-Client/Moonfin-Core/releases/latest'", f"'/repos/{repo}/releases/latest'")
change(service, "update page", "'https://github.com/Moonfin-Client/Moonfin-Core/releases/latest'", f"'https://github.com/{repo}/releases/latest'")
change(service, "check at every start", """      enforceCooldown: true,
      respectNotificationPreference: true,
      suppressIfAlreadyNotified: true,
""", """      enforceCooldown: false,
      respectNotificationPreference: true,
      suppressIfAlreadyNotified: false,
""")
dialog = "lib/ui/widgets/app_update_dialog.dart"
change(dialog, "download button on TV", "        if (!PlatformDetection.isTV)\n          _UpdateOption(", "        if (!PlatformDetection.isTV || Platform.isAndroid)\n          _UpdateOption(")
change(dialog, "install from the dialog", "  if (choice == 'download' &&\n      Platform.isWindows &&",
       "  if (choice == 'download' && Platform.isAndroid) {\n    await installCriterionUpdate(context, update);\n    return;\n  }\n\n  if (choice == 'download' &&\n      Platform.isWindows &&")
change(dialog, "dialog import", "import '../../data/services/app_update_service.dart';\n", "import '../../criterion/criterion_update.dart';\nimport '../../data/services/app_update_service.dart';\n")
banner = "lib/ui/widgets/app_update_banner.dart"
change(banner, "install from the banner", """                launchUrl(
                  update.downloadUri,
                  mode: LaunchMode.externalApplication,
                ),
""", "                installCriterionUpdate(updateContext(context), update),\n")
change(banner, "offer the update on TV", "      if (!mounted || update == null) return;\n",
       "      if (!mounted || update == null) return;\n      if (PlatformDetection.useLeanbackUi) {\n        await askAboutUpdateOnTv(update);\n        return;\n      }\n")
change(banner, "check when the app is opened again", "      unawaited(_check());\n    });\n  }\n", """      unawaited(_check());
    });
    _opened = AppLifecycleListener(onShow: _checkAgain);
  }

  late final AppLifecycleListener _opened;

  /// The app came back from the background: offer the update again.
  void _checkAgain() {
    if (_update != null && !_dismissed) return;
    setState(() {
      _update = null;
      _dismissed = false;
    });
    unawaited(_check());
  }
""")
change(banner, "stop checking", "  void dispose() {\n    _autoDismissTimer?.cancel();\n", "  void dispose() {\n    _opened.dispose();\n    _autoDismissTimer?.cancel();\n")
change(banner, "banner imports", "import 'package:url_launcher/url_launcher.dart';\n\nimport '../../data/services/app_update_service.dart';\n",
       "\nimport '../../criterion/criterion_update.dart';\nimport '../../data/services/app_update_service.dart';\n")

# 4. Android: the installer, its permissions, and a name of its own.
main = "android/app/src/main/kotlin/org/moonfin/androidtv/MainActivity.kt"
change(main, "installer", "        super.configureFlutterEngine(flutterEngine)\n",
       "        super.configureFlutterEngine(flutterEngine)\n        io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CriterionInstaller.CHANNEL)\n            .setMethodCallHandler(CriterionInstaller(this))\n")
manifest = "android/app/src/main/AndroidManifest.xml"
change(manifest, "installer permissions", '    <uses-permission android:name="android.permission.INTERNET"/>\n',
       '    <uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <uses-permission android:name="android.permission.UPDATE_PACKAGES_WITHOUT_USER_ACTION"/>\n')
change(manifest, "installer receiver", "    </application>", '        <receiver android:name="org.moonfin.androidtv.CriterionInstallReceiver" android:exported="false"/>\n    </application>')
gradle = "android/app/build.gradle.kts"
change(gradle, "app name", '"$baseAppName Test"', '"$baseAppName C"')
if 'getenv("MOONFIN_TEST_ID_SUFFIX")' not in (src / gradle).read_text(encoding="utf-8"):
    sys.exit("STOP: separate app id: MOONFIN_TEST_ID_SUFFIX is gone")
print("All changes applied.")
