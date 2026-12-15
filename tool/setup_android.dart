// سكربت تجهيز مشروع أندرويد.
//
// التشغيل من جذر المشروع:   dart run tool/setup_android.dart
//
// يفعل الآتي (ويمكن تشغيله أكثر من مرة بأمان):
//  1) ينسخ ملفات الأصوات من sounds/ إلى res/raw
//  2) ينسخ ملفات Kotlin من tool/android/ إلى مجلد MainActivity
//  3) يعدّل AndroidManifest.xml (نسخة احتياطية .bak قبل أول تعديل)
//  4) يفعّل core library desugaring
//  5) يحذف اختبار القالب الافتراضي (تطبيق العدّاد) إن وُجد

import 'dart:io';

const _templates = [
  'MainActivity.kt',
  'WakeReceiver.kt',
  'AlarmActivity.kt',
  'BootReceiver.kt',
];

const _desugarVersion = '2.1.4';

const _permissions = [
  'POST_NOTIFICATIONS', // عرض الإشعارات
  'VIBRATE', // الاهتزاز
  'RECEIVE_BOOT_COMPLETED', // إعادة الجدولة بعد تشغيل الهاتف
  'SCHEDULE_EXACT_ALARM', // المنبّه الدقيق للإشعارات
  'USE_FULL_SCREEN_INTENT', // إظهار التذكير بملء الشاشة
  'WAKE_LOCK', // إبقاء الجهاز مستيقظًا لحظة التنبيه
  'SYSTEM_ALERT_WINDOW', // الظهور فوق التطبيقات (لفتح شاشة التذكير)
  'USE_BIOMETRIC', // قفل التطبيق بالبصمة أو الوجه
];

const _expectedSounds = ['bell', 'beep', 'calm', 'alarm'];

int _problems = 0;

void _ok(String message) => print('✔ $message');

void _warn(String message) {
  _problems++;
  print('✖ $message');
}

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml');
  if (!manifest.existsSync()) {
    _warn('لم أجد AndroidManifest.xml — شغّل الأمر من جذر مشروع فلاتر.');
    exit(1);
  }

  _copySounds();
  final pkg = _installKotlin();
  if (pkg != null) _patchManifest(manifest, pkg);
  _patchGradle();
  _removeDefaultTest();

  print(_problems == 0
      ? '\nتم. شغّل التطبيق:  flutter run'
      : '\nانتهى مع $_problems مشكلة/مشاكل — راجع الرسائل أعلاه.');
  exit(_problems == 0 ? 0 : 1);
}

// ───────────────────────── 1) الأصوات ─────────────────────────

void _copySounds() {
  final raw = Directory('android/app/src/main/res/raw')
    ..createSync(recursive: true);
  final sounds = Directory('sounds');
  if (!sounds.existsSync()) {
    print('ℹ لا يوجد مجلد sounds؛ ضع فيه bell.wav و beep.wav و calm.wav و alarm.wav.');
    return;
  }

  // أسماء موارد أندرويد: أحرف صغيرة وأرقام وشرطة سفلية فقط.
  final valid = RegExp(r'^[a-z][a-z0-9_]*$');
  final copied = <String>{};
  for (final f in sounds.listSync().whereType<File>()) {
    final fileName = f.uri.pathSegments.last;
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0) continue;
    final base = fileName.substring(0, dot);
    final ext = fileName.substring(dot + 1).toLowerCase();
    if (!const ['wav', 'mp3', 'ogg'].contains(ext)) continue;
    if (!valid.hasMatch(base)) {
      _warn('اسم الصوت "$fileName" غير صالح كمورد أندرويد (استعمل أحرفًا صغيرة وأرقامًا و_ فقط).');
      continue;
    }
    f.copySync('${raw.path}/$fileName');
    copied.add(base);
  }
  _ok('تم نسخ ${copied.length} ملف صوت');
  for (final s in _expectedSounds.where((s) => !copied.contains(s))) {
    print('ℹ لم أجد الصوت "$s" في sounds/ — سيتعذّر تشغيل هذه النغمة.');
  }
}

// ───────────────────────── 2) Kotlin ─────────────────────────

/// يرجع اسم الحزمة، أو null عند الفشل.
String? _installKotlin() {
  final srcRoot = Directory('android/app/src/main');
  File? mainActivity;
  for (final f in srcRoot.listSync(recursive: true).whereType<File>()) {
    if (f.path.endsWith('MainActivity.kt')) mainActivity = f;
  }
  if (mainActivity == null) {
    _warn('لم أجد MainActivity.kt — أنشئ المشروع بـ flutter create (بلغة Kotlin).');
    return null;
  }

  final content = mainActivity.readAsStringSync();
  final match = RegExp(r'package\s+([\w.]+)').firstMatch(content);
  if (match == null) {
    _warn('لم أستطع قراءة اسم الحزمة من MainActivity.kt');
    return null;
  }
  final pkg = match.group(1)!;
  final dir = mainActivity.parent.path;

  for (final name in _templates) {
    final template = File('tool/android/$name');
    if (!template.existsSync()) {
      _warn('القالب tool/android/$name غير موجود.');
      return null;
    }
  }

  // نحتفظ بنسخة من MainActivity الأصلية مرة واحدة فقط.
  final backup = File('$dir/MainActivity.kt.bak');
  if (!content.contains('reminders/wake') && !backup.existsSync()) {
    backup.writeAsStringSync(content);
  }

  for (final name in _templates) {
    final code = File('tool/android/$name')
        .readAsStringSync()
        .replaceAll('__PKG__', pkg);
    File('$dir/$name').writeAsStringSync(code);
  }
  _ok('تم إضافة كود أندرويد الأصلي (الحزمة: $pkg)');
  return pkg;
}

// ───────────────────────── 3) Manifest ─────────────────────────

void _patchManifest(File file, String pkg) {
  final original = file.readAsStringSync();
  var m = original;

  for (final p in _permissions) {
    if (!m.contains('android.permission.$p')) {
      m = m.replaceFirst('<application',
          '<uses-permission android:name="android.permission.$p"/>\n    <application');
    }
  }

  // MainActivity: السماح بالظهور فوق القفل وإشعال الشاشة.
  final mainTag =
      RegExp(r'<activity\b[^>]*MainActivity[^>]*>').firstMatch(m)?.group(0);
  if (mainTag != null && !mainTag.contains('showWhenLocked')) {
    m = m.replaceFirst(
      mainTag,
      mainTag.replaceFirst('<activity',
          '<activity android:showWhenLocked="true" android:turnScreenOn="true"'),
    );
  }

  // (علامة للتحقق من وجوده، المحتوى الذي يُضاف قبل </application>)
  final components = <(String, String)>[
    (
      'ScheduledNotificationReceiver',
      '''
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
'''
    ),
    (
      '$pkg.AlarmActivity',
      '        <activity android:name="$pkg.AlarmActivity" android:exported="false" android:showWhenLocked="true" android:turnScreenOn="true" android:launchMode="singleInstance" android:excludeFromRecents="true" android:theme="@android:style/Theme.DeviceDefault.NoActionBar" />\n'
    ),
    (
      '$pkg.WakeReceiver',
      '        <receiver android:name="$pkg.WakeReceiver" android:exported="false" />\n'
    ),
    (
      '$pkg.BootReceiver',
      '''
        <receiver android:name="$pkg.BootReceiver" android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
            </intent-filter>
        </receiver>
'''
    ),
  ];
  for (final (marker, xml) in components) {
    if (!m.contains(marker)) {
      m = m.replaceFirst('</application>', '$xml    </application>');
    }
  }

  if (m == original) {
    _ok('AndroidManifest.xml جاهز مسبقًا');
    return;
  }
  final backup = File('${file.path}.bak');
  if (!backup.existsSync()) backup.writeAsStringSync(original);
  file.writeAsStringSync(m);
  _ok('تم تعديل AndroidManifest.xml (نسخة احتياطية: ${backup.path})');
}

// ───────────────────────── 4) Gradle ─────────────────────────

void _patchGradle() {
  final kts = File('android/app/build.gradle.kts');
  final groovy = File('android/app/build.gradle');

  if (kts.existsSync()) {
    var g = kts.readAsStringSync();
    var changed = false;
    if (!g.contains('isCoreLibraryDesugaringEnabled')) {
      if (!g.contains('compileOptions {')) {
        _warn('لم أجد compileOptions في build.gradle.kts — أضف desugaring يدويًا.');
        return;
      }
      g = g.replaceFirst('compileOptions {',
          'compileOptions {\n        isCoreLibraryDesugaringEnabled = true');
      changed = true;
    }
    if (!g.contains('coreLibraryDesugaring(')) {
      g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:$_desugarVersion")\n}\n';
      changed = true;
    }
    final minKts = RegExp(r'minSdk\s*=\s*flutter\.minSdkVersion');
    if (minKts.hasMatch(g)) {
      g = g.replaceFirst(minKts, 'minSdk = maxOf(23, flutter.minSdkVersion)');
      changed = true; // flutter_secure_storage يتطلب minSdk 23 فأعلى
    }
    if (changed) {
      kts.writeAsStringSync(g);
      _ok('تم تعديل build.gradle.kts');
    } else {
      _ok('build.gradle.kts جاهز مسبقًا');
    }
  } else if (groovy.existsSync()) {
    var g = groovy.readAsStringSync();
    var changed = false;
    if (!g.contains('coreLibraryDesugaringEnabled')) {
      if (!g.contains('compileOptions {')) {
        _warn('لم أجد compileOptions في build.gradle — أضف desugaring يدويًا.');
        return;
      }
      g = g.replaceFirst('compileOptions {',
          'compileOptions {\n        coreLibraryDesugaringEnabled true');
      changed = true;
    }
    if (!g.contains("coreLibraryDesugaring '")) {
      g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:$_desugarVersion'\n}\n";
      changed = true;
    }
    final minGroovy = RegExp(r'minSdkVersion\s+flutter\.minSdkVersion');
    if (minGroovy.hasMatch(g)) {
      g = g.replaceFirst(minGroovy, 'minSdkVersion Math.max(23, flutter.minSdkVersion)');
      changed = true; // flutter_secure_storage يتطلب minSdk 23 فأعلى
    }
    if (changed) {
      groovy.writeAsStringSync(g);
      _ok('تم تعديل build.gradle');
    } else {
      _ok('build.gradle جاهز مسبقًا');
    }
  } else {
    _warn('لم أجد android/app/build.gradle(.kts) — شغّل الأمر من جذر المشروع.');
  }
}

// ───────────────────────── 5) اختبار القالب ─────────────────────────

void _removeDefaultTest() {
  final t = File('test/widget_test.dart');
  // نحذفه فقط إن كان اختبار تطبيق العدّاد الافتراضي.
  if (t.existsSync() && t.readAsStringSync().contains('MyApp')) {
    t.deleteSync();
    _ok('تم حذف اختبار القالب الافتراضي');
  }
}
