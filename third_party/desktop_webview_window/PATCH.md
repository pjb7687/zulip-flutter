desktop_webview_window 0.4.3 (Apache-2.0, see LICENSE), as on pub.dev, without
its Linux plugin: the app signs in on Linux through the browser (the
.desktop file hands the app its links), so the Linux app does not link
WebKitGTK, whose 4.0 and 4.1 libraries no one distribution has both of.
Brought in by dependency_overrides in the app's pubspec.yaml.
