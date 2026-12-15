import 'dart:convert';

import 'package:crypto/crypto.dart';

/// أقل عدد نقاط في النقش.
const patternMinNodes = 4;

/// عدد المحاولات الخاطئة المسموحة قبل أول إيقاف مؤقت.
const maxFreeAttempts = 5;

/// العقد مرقّمة 0..8 (3×3) من الأعلى لليسار.
/// إن كان الخط المستقيم بين [a] و[b] يمر بعقدة وسطية (مثل 0 → 2 يمر بـ 1)
/// نرجع رقمها، وإلا null. نفس سلوك قفل أندرويد.
int? intermediateNode(int a, int b) {
  final r1 = a ~/ 3, c1 = a % 3;
  final r2 = b ~/ 3, c2 = b % 3;
  final dr = (r2 - r1).abs(), dc = (c2 - c1).abs();
  if (dr == 0 && dc == 0) return null;
  if (dr % 2 != 0 || dc % 2 != 0) return null;
  return ((r1 + r2) ~/ 2) * 3 + (c1 + c2) ~/ 2;
}

String patternKey(List<int> pattern) => pattern.join('-');

/// بصمة النقش: SHA-256 مع ملح عشوائي وعدة آلاف دورة.
/// ملاحظة: النقش 3×3 له عدد محدود من الاحتمالات، لذلك الحماية الحقيقية
/// هي التخزين الآمن + إيقاف المحاولات، وليس قوة الـ hash وحدها.
String hashPattern(List<int> pattern, String salt) {
  var digest = sha256.convert(utf8.encode('$salt:${patternKey(pattern)}')).bytes;
  final saltBytes = utf8.encode(salt);
  for (var i = 0; i < 5000; i++) {
    digest = sha256.convert([...digest, ...saltBytes]).bytes;
  }
  return base64Encode(digest);
}

/// مدة الإيقاف بعد [failures] محاولة خاطئة متتالية:
/// صفر قبل الخامسة، ثم 30 ثانية تتضاعف مع كل محاولة (بحد أقصى ~64 دقيقة).
Duration lockoutDuration(int failures) {
  if (failures < maxFreeAttempts) return Duration.zero;
  final exp = (failures - maxFreeAttempts) > 7 ? 7 : failures - maxFreeAttempts;
  return Duration(seconds: 30 * (1 << exp));
}
