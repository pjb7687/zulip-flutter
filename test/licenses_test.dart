import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zulip/licenses/extra_licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, String>> licenses() async {
    final byPackage = <String, String>{};
    await for (final entry in LicenseRegistry.licenses) {
      final text = entry.paragraphs.map((p) => p.text).join('\n');
      for (final package in entry.packages) {
        byPackage.update(package, (t) => '$t\n$text', ifAbsent: () => text);
      }
    }
    return byPackage;
  }

  tearDown(() {
    LicenseRegistry.reset();
    debugDefaultTargetPlatformOverride = null;
  });

  test('the extra licenses name their authors, on Android with its libraries', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    registerExtraLicenses();
    final byPackage = await licenses();
    expect(byPackage['Pretendard'], contains('Kil Hyung-jin'));
    expect(byPackage['Pretendard'], contains('SIL OPEN FONT LICENSE'));
    expect(byPackage['Zulip Server'], contains('Kandra Labs, Inc.'));
    expect(byPackage['Zulip Server'], contains('github.com/zulip/zulip'));
    expect(byPackage['Zulip Server'], contains('TERMS AND CONDITIONS FOR USE'));
    expect(byPackage['emoji-data'], contains('Cal Henderson'));
    expect(byPackage['Cronet'], contains('The Chromium Authors'));
    expect(byPackage['Kotlin'], contains('JetBrains'));
    expect(byPackage['AndroidX (Android Jetpack)'], contains('The Android Open Source Project'));
    expect(byPackage['desugar_jdk_libs (OpenJDK)'], contains('Classpath'));
    // From Google's own notices in its AARs.
    expect(byPackage['Protocol Buffers for Java'], contains('Google Inc.'));
    expect(byPackage['JSR 305'], contains('JSR305 expert group'));
  });

  test('on Windows, the SDKs the plugins link', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    registerExtraLicenses();
    final byPackage = await licenses();
    expect(byPackage['WebView2 SDK'], contains('Microsoft Corporation'));
    expect(byPackage['Firebase C++ SDK'], contains('Apache License'));
    expect(byPackage.keys, isNot(contains('Cronet')));
  });

  test('elsewhere, only what every platform ships', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    registerExtraLicenses();
    final byPackage = await licenses();
    expect(byPackage.keys, containsAll(['Pretendard', 'Material Icons', 'Zulip Server', 'emoji-data']));
    expect(byPackage.keys, isNot(contains('Cronet')));
    expect(byPackage.keys, isNot(contains('WebView2 SDK')));
  });
}
