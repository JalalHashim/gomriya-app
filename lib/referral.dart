/// Pure referral rules: one code per customer, invitee gets REF10,
/// referrer earns points only after the invitee's first confirmed
/// (payment-approved) order. Points count toward lifetime/membership.
class ReferralRules {
  static const inviteeCouponCode = 'REF10';
  static const inviteePercent = 10;
  static const referrerPoints = 100;
  static const couponExpiryHours = 48;

  /// Codes look like GMR-7K2P9Q (unambiguous alphabet, no 0/O/1/I).
  static final _codeRe = RegExp(r'^GMR-[A-HJ-NP-Z2-9]{6}$');

  static String normalizeCode(String raw) {
    var c = raw.trim().toUpperCase().replaceAll(RegExp(r'[\s_]'), '');
    if (!c.contains('-') && c.startsWith('GMR') && c.length == 9) {
      c = 'GMR-${c.substring(3)}';
    }
    return c;
  }

  static bool isValidCode(String raw) => _codeRe.hasMatch(normalizeCode(raw));

  static String shareText(String code) =>
      'تعالي جرّبي قُمرية، بتجيب ليك قطع شي إن لحد بابك في السودان '
      'والدفع ببنكك. استعملي كود دعوتي $code عند التسجيل '
      'وحيوصلك كوبون خصم $inviteePercent%.';
}
