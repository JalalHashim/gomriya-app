import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/bankak_ocr.dart';

void main() {
  test('green تحويلات layout: value left of Arabic label', () {
    // Synthetic data only — same layout/format as a real Bankak notice.
    const text = '''
تحويلات
123456789012 رقم العملية
31-Dec-2026 13:20:57 التاريخ و الزمن
0001 2222 3333 4444 من حساب
5555 6666 7777 8888 الى حساب
فريدة محمد احمد إسم المرسل اليه
N/A رقم الموبايل
N/A التعليق
1,250,000.00 المبلغ
''';
    final r = parseBankakText(text);
    expect(r['bankak_amount'], 1250000.00);
    expect(r['bankak_trx_id'], '123456789012');
    expect(r['bankak_date'], contains('31-Dec-2026'));
    expect(r['bankak_to_account'], '5555666677778888');
    expect(r['bankak_to_name'], contains('فريدة'));
  });

  test('label-first layout still parses', () {
    const text = 'المبلغ: 250,000.00\nرقم العملية: 987654321098\n'
        'التاريخ: 01-Jan-2027 09:00:00\nالى حساب: 1111 2222 3333 4444\n'
        'اسم المرسل اليه: فريدة محمد';
    final r = parseBankakText(text);
    expect(r['bankak_amount'], 250000.00);
    expect(r['bankak_trx_id'], '987654321098');
    expect(r['bankak_to_account'], '1111222233334444');
  });
  test('English labels format', () {
    const text = 'Transfers\n'
        'Transaction ID: 123456789012\n'
        'Date & Time: 31-Dec-2026 13:20:57\n'
        'From Account: 0001 2222 3333 4444\n'
        'To Account: 5555 6666 7777 8888\n'
        'Recipient: Farida Mohamed\n'
        'Mobile: N/A\nComment: N/A\n'
        'Amount: 1,250,000.00 SDG';
    final r = parseBankakText(text);
    expect(r['bankak_amount'], 1250000.00);
    expect(r['bankak_trx_id'], '123456789012');
    expect(r['bankak_date'], contains('31-Dec-2026'));
    expect(r['bankak_to_account'], '5555666677778888');
    expect(r['bankak_to_name'], contains('Farida'));
  });

  test('amount 3,100,000.00 is not truncated to 3 (OCR separator variants)',
      () {
    // Synthetic values in the exact reported format/layout.
    for (final amountText in [
      '3,100,000.00', // commas as printed
      '3.100.000.00', // commas misread as periods
      '3 , 100 , 000 . 00', // spaces around separators
      '3 100 000.00', // spaces as thousands separators
      '٣٬١٠٠٬٠٠٠٫٠٠', // Arabic-Indic digits/separators
    ]) {
      final en = parseBankakText('Transfers\n'
          'Transaction ID: 123456789012\n'
          'To Account: 5555 6666 7777 8888\n'
          'Amount $amountText');
      expect(en['bankak_amount'], 3100000.00, reason: amountText);
      final ar = parseBankakText('تحويلات\n'
          '123456789012 رقم العملية\n'
          '$amountText المبلغ');
      expect(ar['bankak_amount'], 3100000.00, reason: amountText);
    }
    // Label and value on separate OCR lines.
    final split = parseBankakText('Amount\n3,100,000.00');
    expect(split['bankak_amount'], 3100000.00);
  });
}
