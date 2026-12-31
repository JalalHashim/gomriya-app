import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// On-device OCR of a Bankak transfer notice. Assist only: the admin still
/// verifies the real account record before approving payment.
///
/// iOS uses Apple Vision (native, via method channel) — ML Kit crashed
/// natively in sideloaded iOS builds. Android uses ML Kit.
const _visionChannel = MethodChannel('gomriya/vision_ocr');

Future<Map<String, dynamic>> readBankakNotice(String path) async {
  try {
    if (Platform.isIOS) {
      final text = await _visionChannel
          .invokeMethod<String>('recognize', {'path': path})
          .timeout(const Duration(seconds: 20));
      return parseBankakText(text ?? '');
    }
  } catch (_) {
    return parseBankakText('');
  }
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

/// Parses Bankak notices, including the green «تحويلات» screen where the
/// value sits LEFT of its Arabic label on the same row:
///   5,000,000.00        المبلغ
///   31-Dec-2026 13:20:57  التاريخ و الزمن
/// OCR may emit value-before-label, label-before-value, or separate lines,
/// so extraction is pattern-based with label proximity as a hint only.
Map<String, dynamic> parseBankakText(String rawText) {
  // Normalize Arabic-Indic digits and separators.
  var text = rawText.replaceAllMapped(RegExp(r'[٠-٩]'),
      (m) => '${m.group(0)!.codeUnitAt(0) - 0x660}');
  text = text.replaceAll('٫', '.').replaceAll('٬', ',').replaceAll('،', ',');
  // OCR often splits money with spaces around separators ("3 , 100 , 000 . 00")
  // or reads thousands commas as periods ("3.100.000.00"). Collapse the
  // spaces so the whole amount is one token, never just its leading group.
  for (var i = 0; i < 4; i++) {
    text = text.replaceAllMapped(
        RegExp(r'(\d)\s+([.,])\s*(\d)'), (m) => '${m[1]}${m[2]}${m[3]}');
    text = text.replaceAllMapped(
        RegExp(r'(\d)([.,])\s+(\d)'), (m) => '${m[1]}${m[2]}${m[3]}');
  }

  String after(List<String> labels) {
    for (final label in labels) {
      final m = RegExp('$label[ \\t]*[:\\-]?[ \\t]*([^\\n]+)', caseSensitive: false)
          .firstMatch(text);
      if (m != null && m.group(1)!.trim().isNotEmpty) {
        return m.group(1)!.trim();
      }
      // Value before label on the same line (RTL row read LTR).
      final b = RegExp('([^\\n]+?)\\s+$label\\s*\$',
              caseSensitive: false, multiLine: true)
          .firstMatch(text);
      if (b != null && b.group(1)!.trim().isNotEmpty) {
        return b.group(1)!.trim();
      }
    }
    return '';
  }

  // Amount: prefer a money token near the المبلغ/Amount label (either side,
  // possibly on the next line), else the largest money-formatted number.
  // Thousands separators may be commas, periods, or spaces (OCR variants);
  // the final separator with 2 digits is the decimal part. Account/trx
  // numbers are grouped in 4s / have no decimal part, so they don't match.
  double? parseMoney(String token) {
    final parts = token.replaceAll(' ', '').split(RegExp(r'[.,]'));
    if (parts.length == 1) return double.tryParse(parts[0]);
    if (parts.last.length == 2) {
      // Last separator is decimal; earlier ones are thousands.
      return double.tryParse(
          '${parts.sublist(0, parts.length - 1).join()}.${parts.last}');
    }
    // All separators are thousands (e.g. 3.100.000 or 3,100,000).
    return double.tryParse(parts.join());
  }

  final moneyRe = RegExp(
      r'(?<![\d.,])\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?(?!\d)'
      r'|(?<![\d.,])\d{1,3}(?: \d{3})+[.,]\d{2}(?!\d)'
      r'|(?<![\d.,])\d+[.,]\d{2}(?!\d)');
  List<double> moneyIn(String s) => moneyRe
      .allMatches(s)
      .map((m) => parseMoney(m.group(0)!))
      .whereType<double>()
      .toList();

  double? amount;
  for (final label in ['المبلغ', 'Amount']) {
    final idx = text.toLowerCase().indexOf(label.toLowerCase());
    if (idx < 0) continue;
    final start = idx - 40 < 0 ? 0 : idx - 40;
    final end = idx + label.length + 60 > text.length
        ? text.length
        : idx + label.length + 60;
    final near = moneyIn(text.substring(start, end));
    if (near.isNotEmpty) {
      amount = near.reduce((a, b) => a > b ? a : b);
      break;
    }
  }
  if (amount == null) {
    final all = moneyIn(text);
    if (all.isNotEmpty) amount = all.reduce((a, b) => a > b ? a : b);
  }

  // Transaction id: رقم العملية row, else a standalone 9-14 digit number
  // that is not part of a grouped account number.
  var trx = after(['رقم العملية', 'Trx ID', 'Transaction ID', 'Trx']);
  trx = RegExp(r'\d{9,14}').firstMatch(trx)?.group(0) ?? '';
  if (trx.isEmpty) {
    for (final m in RegExp(r'(?<!\d )(\d{9,14})(?! \d)').allMatches(text)) {
      trx = m.group(1)!;
      break;
    }
  }

  // Date: 31-Dec-2026 13:20:57 style, else labelled row.
  var date = RegExp(
          r'\d{1,2}[-/ ](?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec|\d{1,2})[-/ ]\d{2,4}(?:\s+\d{1,2}:\d{2}(?::\d{2})?)?',
          caseSensitive: false)
      .firstMatch(text)
      ?.group(0);
  date ??= after(['التاريخ و الزمن', 'التاريخ والزمن', 'التاريخ', 'Date & Time', 'Date']);

  // Recipient account: الى حساب row (grouped 4x4), else second grouped acct.
  var toAccount = after(['الى حساب', 'إلى حساب', 'To Account', 'Account No'])
      .replaceAll(RegExp(r'[^0-9]'), '');
  if (toAccount.length < 8) {
    final grouped = RegExp(r'\d{4} \d{4} \d{4} \d{4}')
        .allMatches(text)
        .map((m) => m.group(0)!.replaceAll(' ', ''))
        .toList();
    toAccount = grouped.length >= 2 ? grouped[1] : (grouped.firstOrNull ?? '');
  }

  // Recipient name: إسم المرسل اليه row (either side of the label).
  var toName = after([
    'إسم المرسل اليه', 'اسم المرسل اليه', 'إسم المرسل إليه', 'اسم المرسل إليه',
    'اسم المستفيد', 'To Account Title', 'Account Title', 'Recipient Name', 'Recipient', 'Beneficiary',
  ]);
  toName = toName.replaceAll(RegExp(r'^(N/A|NA)$', caseSensitive: false), '').trim();

  return {
    'bankak_amount': amount,
    'bankak_trx_id': trx,
    'bankak_date': date ?? '',
    'bankak_to_account': toAccount,
    'bankak_to_name': toName,
    'raw': rawText,
  };
}
