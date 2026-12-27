import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// Turns what a person typed (0977123456, 977 123 456, +260977123456) into
/// +260977123456. Returns null unless it is a valid Zambian mobile number.
String? toZambianE164(String input) {
  final raw = input.trim();
  if (raw.isEmpty) return null;
  try {
    final p = PhoneNumber.parse(raw, callerCountry: IsoCode.ZM);
    if (p.countryCode != '260') return null;
    if (!p.isValid(type: PhoneNumberType.mobile)) return null;
    return '+${p.countryCode}${p.nsn}';
  } catch (_) {
    return null;
  }
}

/// +260977123456 -> +260977 \u2022\u2022\u2022\u202256 (hides the middle digits)
String maskPhone(String e164) {
  if (e164.length < 8) return e164;
  final tail = e164.substring(e164.length - 2);
  final head = e164.substring(0, 6);
  return '$head\u2022\u2022\u2022\u2022$tail';
}
