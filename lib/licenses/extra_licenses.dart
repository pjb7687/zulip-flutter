import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds to the app's license page what the app ships beyond its Dart
/// packages and Flutter itself, whose licenses Flutter lists on its own:
/// the font, the emoji data, on Android the Java and Kotlin libraries the
/// plugins and the app pull in through Gradle, and on Windows the native
/// SDKs the plugins link.
///
/// Google's Android libraries carry their own notices, which
/// assets/licenses/google_bundled.json holds (tool/android_licenses.dart
/// makes it).  When a plugin or Firebase changes, run that tool again and
/// check [_android] against `./gradlew :app:dependencies` in android/.
void registerExtraLicenses() => LicenseRegistry.addLicense(_entries);

Stream<LicenseEntry> _entries() async* {
  final android = defaultTargetPlatform == TargetPlatform.android;
  final windows = defaultTargetPlatform == TargetPlatform.windows;
  final linux = defaultTargetPlatform == TargetPlatform.linux;
  final texts = <String, String>{};
  for (final notice in [..._everywhere, if (android) ..._android, if (windows) ..._windows, if (linux) ..._linux]) {
    final license = notice.license;
    yield LicenseEntryWithLineBreaks(notice.packages, [
      ?notice.notice,
      if (license != null) texts[license] ??= await rootBundle.loadString(license),
    ].join('\n\n'));
  }
  if (!android) return;
  final bundled = jsonDecode(await rootBundle.loadString('assets/licenses/google_bundled.json')) as List;
  for (final entry in bundled.cast<Map<String, dynamic>>()) {
    yield LicenseEntryWithLineBreaks(
        (entry['packages'] as List).cast<String>(), entry['text'] as String);
  }
}

/// One library's notice: its copyright lines and what it is, then the full
/// text of its license from an asset.
class _Notice {
  const _Notice(this.packages, this.notice, [this.license]);

  /// The names the license page lists it under.  A name Google's own
  /// notices use too ("Kotlin", "Firebase") puts both under one name.
  final List<String> packages;
  final String? notice;

  /// An asset with the license's text.
  final String? license;
}

const _apache = 'assets/licenses/Apache-2.0.txt';
const _gpl2Classpath = 'assets/licenses/GPL-2.0-with-classpath-exception.txt';

const _everywhere = [
  _Notice(['Pretendard'], null, 'assets/fonts/Pretendard-LICENSE.txt'),
  _Notice(['Twemoji Country Flags'], '''
The national flags on Windows: a subset of Twemoji Mozilla
(https://github.com/mozilla/twemoji-colr), made by country-flag-emoji-polyfill
(https://github.com/talkjs/country-flag-emoji-polyfill).

Twemoji graphics copyright Twitter, Inc and other contributors, licensed under
CC-BY 4.0 (https://creativecommons.org/licenses/by/4.0/).'''),
  _Notice(['Material Icons'], '''
The Material Icons font, from the Flutter SDK.
https://github.com/google/material-design-icons

Copyright Google LLC

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Zulip Server'], '''
The emoji names and categories in the app's emoji picker (assets/emoji.json) come from Zulip Server's emoji catalog.

이모지 선택 화면의 이모지 이름과 분류는 Zulip Server의 이모지 목록에서 가져왔습니다.

https://github.com/zulip/zulip

Copyright 2012–2015 Dropbox, Inc., 2015–2021 Kandra Labs, Inc., and contributors

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this project except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

The software includes some works released by third parties under other
free and open source licenses. Those works are redistributed under the
license terms under which the works were received. For more details,
see the ``docs/THIRDPARTY`` file included with this distribution.''', _apache),
  _Notice(['emoji-data'], '''
The emoji picker's emoji and their categories come, through Zulip Server, from emoji-data.
https://github.com/iamcal/emoji-data

The MIT License (MIT)

Copyright (c) 2013 Cal Henderson

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.'''),
];

/// The Android app's libraries from Gradle, besides Flutter's own.
const _android = [
  _Notice(['AndroidX (Android Jetpack)'], '''
The AndroidX libraries (androidx.activity, annotation, browser, collection, core, datastore, exifinterface, fragment, lifecycle, media, savedstate, window and the others they use).
https://developer.android.com/jetpack/androidx

Copyright The Android Open Source Project

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Kotlin'], '''
The Kotlin standard library (org.jetbrains.kotlin:kotlin-stdlib).
https://github.com/JetBrains/kotlin

Copyright 2010-2024 JetBrains s.r.o. and Kotlin Programming Language contributors.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Kotlin coroutines'], '''
kotlinx.coroutines (org.jetbrains.kotlinx:kotlinx-coroutines-core, kotlinx-coroutines-android, kotlinx-coroutines-play-services).
https://github.com/Kotlin/kotlinx.coroutines

Copyright 2016-2021 JetBrains s.r.o.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['kotlinx_serialization'], '''
kotlinx.serialization (org.jetbrains.kotlinx:kotlinx-serialization-core).
https://github.com/Kotlin/kotlinx.serialization

Copyright 2017-2021 JetBrains s.r.o.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['JetBrains Java Annotations'], '''
org.jetbrains:annotations
https://github.com/JetBrains/java-annotations

Copyright 2000-2021 JetBrains s.r.o.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Firebase'], '''
The Firebase Android SDK (com.google.firebase: firebase-common, firebase-components, firebase-messaging, firebase-installations, firebase-encoders, firebase-datatransport and the others they use) and Google Data Transport (com.google.android.datatransport), for push notifications.
https://github.com/firebase/firebase-android-sdk

Copyright Google LLC

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Google Play services'], '''
The Google Play services client libraries (com.google.android.gms: play-services-base, play-services-basement, play-services-tasks, play-services-cloud-messaging, play-services-stats, play-services-cronet).

Copyright Google LLC

These libraries are provided under the Android Software Development Kit License (https://developer.android.com/studio/terms), not an open source license. The open source software in them is listed on this page under its own names.'''),
  _Notice(['Cronet'], '''
The Cronet API (org.chromium.net:cronet-api, cronet-shared), from Chromium. The app's HTTP client, cronet_http, uses it with the Cronet that Google Play services provides.
https://chromium.googlesource.com/chromium/src/+/HEAD/components/cronet

Copyright 2015 The Chromium Authors

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

   * Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
   * Redistributions in binary form must reproduce the above
copyright notice, this list of conditions and the following disclaimer
in the documentation and/or other materials provided with the
distribution.
   * Neither the name of Google LLC nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'''),
  _Notice(['Tink'], '''
Tink (com.google.crypto.tink:tink-android), which flutter_secure_storage uses.
https://github.com/tink-crypto/tink-java

Copyright Google LLC

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Gson'], '''
Gson (com.google.code.gson:gson), which flutter_local_notifications uses.
https://github.com/google/gson

Copyright 2008 Google Inc.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Okio'], '''
Okio (com.squareup.okio:okio), which AndroidX DataStore uses.
https://github.com/square/okio

Copyright 2013 Square, Inc.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['ReLinker'], '''
ReLinker (com.getkeepsafe.relinker:relinker), which android_file_picker uses.
https://github.com/KeepSafe/ReLinker

Copyright 2015 - 2016 KeepSafe Software, Inc.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Guava'], '''
Guava's ListenableFuture (com.google.guava:listenablefuture).
https://github.com/google/guava

Copyright (C) 2007 The Guava Authors

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['JSR 330'], '''
javax.inject (javax.inject:javax.inject).
https://github.com/javax-inject/javax-inject

Copyright (C) 2009 The JSR-330 Expert Group

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['JSpecify'], '''
org.jspecify:jspecify
https://github.com/jspecify/jspecify

Copyright 2018-2020 The JSpecify Authors.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['Error Prone'], '''
Error Prone annotations (com.google.errorprone:error_prone_annotations).
https://github.com/google/error-prone

Copyright 2015 The Error Prone Authors.

Licensed under the Apache License, Version 2.0.''', _apache),
  _Notice(['desugar_jdk_libs (OpenJDK)'], '''
Parts of the Java class library from OpenJDK, which Android's build adds to the app so that newer Java APIs work on older Android versions (com.android.tools:desugar_jdk_libs).
https://github.com/google/desugar_jdk_libs

Copyright (c) Oracle and/or its affiliates. All rights reserved.

Licensed under the GNU General Public License, version 2, with the Classpath Exception. The source code is available at https://github.com/google/desugar_jdk_libs.''', _gpl2Classpath),
];

/// What the Windows plugins link beyond their Dart and C++ code: the files
/// are the SDKs' own, as downloaded by the build (see the plugins'
/// windows/CMakeLists.txt). When a plugin changes its SDK version, copy them
/// again from build/windows/x64.
const _linux = [
  _Notice(['Noto Color Emoji'], '''
The emoji on Linux: Noto Color Emoji 2.047 (https://github.com/googlefonts/noto-emoji).

Copyright 2022 Google Inc.

Licensed under the SIL Open Font License, Version 1.1.''', 'assets/licenses/OFL-1.1.txt'),
];

const _windows = [
  _Notice(['WebView2 SDK'], '''
The Microsoft Edge WebView2 SDK (Microsoft.Web.WebView2 1.0.4258.31), whose loader desktop_webview_window links for the sign-in window.
https://www.nuget.org/packages/Microsoft.Web.WebView2''', 'assets/licenses/WebView2-SDK-LICENSE.txt'),
  _Notice(['WebView2 SDK'], null, 'assets/licenses/WebView2-SDK-NOTICE.txt'),
  _Notice(['Firebase C++ SDK'], '''
The Firebase C++ SDK 14.2.0 (firebase_app), which firebase_core links. Its notices follow, for the SDK and the libraries in it.
https://github.com/firebase/firebase-cpp-sdk''', 'assets/licenses/Firebase-CPP-SDK-NOTICES.txt'),
];
