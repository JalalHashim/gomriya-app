import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// On-device OCR of a Bankak transfer notice. Assist only: the admin still
/// verifies the real account record before approving payment.
Future<Map<String, dynamic>> readBankakNotice(String path) async {
  // ML Kit text recognition crashes natively on iOS in sideloaded builds
  // (process exits, uncatchable from Dart). OCR is assist-only, so on iOS
  // we skip it entirely: the notice image still uploads and the admin
  // verifies the real account record. Android keeps on-device OCR.
  if (Platform.isIOS) return parseBankakText('');
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    return parseBankakText(result.text);
  } catch (_) {
    return parseBankakText('');
  } finally {
    try { await recognizer.close(); } catch (_) {}
  }
}

Map<String, dynamic> parseBankakText(String text) {
  String after(List<String> labels) {
    for (final label in labels) {
      final m = RegExp('$label\\s*[:\\-]?\\s*([^\\n]+)', caseSensitive: false)
          .firstMatch(text);
      if (m != null) return m.group(1)!.trim();
    }
    return '';
  }

  var amountText = after(['Amount', 'المبلغ']);
  if (amountText.isEmpty) {
    amountText = RegExp(r'([\d,]+(?:\.\d{1,2})?)\s*(?:SDG|جنيه)')
            .firstMatch(text)
            ?.group(1) ??
        '';
  }
  final amount = double.tryParse(
      amountText.replaceAll(',', '').replaceAll(RegExp(r'[^0-9.]'), ''));
  var trx = after(['Trx ID', 'Transaction ID', 'Trx', 'رقم العملية']);
  trx = RegExp(r'[A-Za-z0-9\-]{6,}').firstMatch(trx)?.group(0) ?? trx;
  return {
    'bankak_amount': amount,
    'bankak_trx_id': trx,
    'bankak_date': after(['Date & Time', 'Date and Time', 'Date', 'التاريخ']),
    'bankak_to_account':
        after(['To Account', 'Account No', 'رقم الحساب']).replaceAll(' ', ''),
    'bankak_to_name':
        after(['To Account Title', 'Account Title', 'اسم المستفيد']),
    'raw': text,
  };
}
