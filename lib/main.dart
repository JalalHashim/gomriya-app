import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'policies.dart';
import 'resolver.dart';

const plum = Color(0xFF5C2440);
const terracotta = Color(0xFFB06242);
const rose = Color(0xFFC98D7E);
const slate = Color(0xFF607482);
const gold = Color(0xFFC4964A);
const cream = Color(0xFFFBF6EF);
const ink = Color(0xFF3A262C);
const muted = Color(0xFF856C69);
const line = Color(0xFFEEE0D6);
const soft = Color(0xFFF7ECE4);

String fmt(num n) {
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class Product {
  final String id, name, desc, image;
  final num priceSar;
  final List<String> sizes, colors;
  const Product(
    this.id,
    this.name,
    this.desc,
    this.image,
    this.priceSar, {
    this.sizes = const ['S', 'M', 'L', 'XL', '2XL'],
    this.colors = const [],
  });
  bool get networkImage => image.startsWith('http');
}

Widget productImage(Product p, {double? height, double? width}) =>
    p.networkImage
    ? Image.network(
        p.image,
        height: height,
        width: width,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          height: height,
          color: soft,
          child: const Icon(Icons.image_not_supported_outlined, color: muted),
        ),
      )
    : Image.asset(p.image, height: height, width: width, fit: BoxFit.cover);

const catalogue = [
  Product(
    'abaya',
    'عباية سوداء بتطريز ذهبي',
    'قماش انسيابي خفيف، تطريز على الأكمام والحافة، وحزام اختياري، ومقاسات متعددة',
    'assets/images/abaya.webp',
    129,
  ),
  Product(
    'dress',
    'فستان ساتان وردي',
    'ساتان ناعم بلمعة هادئة، قصة انسيابية تناسب المناسبات والسهرات',
    'assets/images/dress.webp',
    82,
  ),
];

class Store extends ChangeNotifier {
  SharedPreferences? _p;
  String name = '', email = '', phone = '';
  bool loggedIn = false;
  int points = 0;
  List<Map<String, dynamic>> cart = [];
  List<Map<String, dynamic>> orders = [];
  List<String> favourites = [];
  String? coupon;
  static const rate = 3519;
  static const servicePct = 0.08;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    name = _p!.getString('name') ?? '';
    email = _p!.getString('email') ?? '';
    phone = _p!.getString('phone') ?? '';
    loggedIn = _p!.getBool('loggedIn') ?? false;
    points = _p!.getInt('points') ?? 0;
    cart = _decode(_p!.getString('cart'));
    orders = _decode(_p!.getString('orders'));
    favourites = _p!.getStringList('favourites') ?? [];
    notifyListeners();
  }

  List<Map<String, dynamic>> _decode(String? s) =>
      s == null ? [] : (jsonDecode(s) as List).cast<Map<String, dynamic>>();

  Future<void> save() async {
    await _p!.setString('name', name);
    await _p!.setString('email', email);
    await _p!.setString('phone', phone);
    await _p!.setBool('loggedIn', loggedIn);
    await _p!.setInt('points', points);
    await _p!.setString('cart', jsonEncode(cart));
    await _p!.setString('orders', jsonEncode(orders));
    await _p!.setStringList('favourites', favourites);
    notifyListeners();
  }

  double get cartSar =>
      cart.fold(0, (a, e) => a + (e['priceSar'] as num) * (e['qty'] as num));
  double get shipSar => cart.isEmpty ? 0 : 24;
  double get serviceSar => cartSar * servicePct;
  double get discountSar => coupon == 'GMR15' ? cartSar * 0.15 : 0;
  double get totalSar => cartSar + shipSar + serviceSar - discountSar;
  int get totalSdg => (totalSar * rate).round();

  void addToCart(Product p, String size) {
    final i = cart.indexWhere((e) => e['id'] == p.id && e['size'] == size);
    if (i >= 0) {
      cart[i]['qty'] = (cart[i]['qty'] as int) + 1;
    } else {
      cart.add({
        'id': p.id,
        'name': p.name,
        'image': p.image,
        'priceSar': p.priceSar,
        'size': size,
        'qty': 1,
      });
    }
    save();
  }

  Future<Map<String, dynamic>> placeOrder(String? noticePath) async {
    final order = <String, dynamic>{
      'no': 1043 + orders.length,
      'items': cart.map((e) => '${e['name']}، مقاس ${e['size']}').join(' و'),
      'totalSdg': totalSdg,
      'status': 'بانتظار تأكيد الدفع',
      'stage': 0,
      'notice': noticePath,
      'date': DateTime.now().toIso8601String(),
    };
    orders.insert(0, order);
    points += (totalSar / 2).round();
    cart = [];
    coupon = null;
    await save();
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid != null) {
        String? noticeUrl;
        if (noticePath != null) {
          final ext = noticePath.split('.').last.toLowerCase();
          final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
          await client.storage
              .from('bankak-notices')
              .upload(path, File(noticePath));
          noticeUrl = path;
        }
        await client.from('orders').insert({
          'user_id': uid,
          'customer_name': name,
          'customer_phone': phone,
          'customer_email': email,
          'items': order['items'],
          'total_sdg': order['totalSdg'],
          'status': order['status'],
          'payment_status': 'pending',
          'bankak_notice_url': noticeUrl,
        });
      }
    } catch (_) {}
    return order;
  }
}

final store = Store();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
  } catch (_) {}
  await store.load();
  runApp(const GomriyaApp());
}

class GomriyaApp extends StatelessWidget {
  const GomriyaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gomriya',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'PlexArabic',
        scaffoldBackgroundColor: cream,
        colorScheme: ColorScheme.fromSeed(
          seedColor: plum,
          surface: cream,
          primary: plum,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: cream,
          foregroundColor: ink,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: plum, width: 1.6),
          ),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: FadeSlidePageTransitionsBuilder(),
            TargetPlatform.iOS: FadeSlidePageTransitionsBuilder(),
          },
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: plum,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            textStyle: const TextStyle(
              fontFamily: 'ElMessiri',
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      home: const SplashPage(),
    );
  }
}

TextStyle head(double s, [Color c = ink]) => TextStyle(
  fontFamily: 'ElMessiri',
  fontSize: s,
  fontWeight: FontWeight.w700,
  color: c,
);

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

class FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeSlidePageTransitionsBuilder();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.035),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Gentle staggered entrance: fade + rise + slight scale.
class RiseIn extends StatelessWidget {
  final Widget child;
  final int index;
  const RiseIn({super.key, required this.child, this.index = 0});
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 520 + index * 90),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - t)),
          child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
        ),
      ),
      child: child,
    );
  }
}

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});
  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 7))
      ..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Animation<double> _seg(double a, double b) => CurvedAnimation(
    parent: _c,
    curve: Interval(a, b, curve: Curves.easeOutCubic),
  );

  Widget _rise(Animation<double> a, Widget child, {double dy = 26}) =>
      AnimatedBuilder(
        animation: a,
        builder: (_, child) => Opacity(
          opacity: a.value.clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, dy * (1 - a.value)),
            child: child,
          ),
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final kenBurns = Tween(
      begin: 1.0,
      end: 1.09,
    ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut));
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: kenBurns,
            builder: (_, child) => Transform.scale(
              scale: kenBurns.value,
              alignment: const Alignment(0, -0.25),
              child: child,
            ),
            child: Image.asset(
              'assets/images/splash-hero.webp',
              fit: BoxFit.cover,
            ),
          ),
          // Professional multi-stop fade into cream + soft top scrim so the
          // status bar stays readable on every device.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.16, 0.34, 0.52, 0.66, 0.79, 0.90, 1.0],
                colors: [
                  Color(0x33000000),
                  Colors.transparent,
                  Colors.transparent,
                  Color(0x14FBF6EF),
                  Color(0x40FBF6EF),
                  Color(0x8CFBF6EF),
                  Color(0xD9FBF6EF),
                  cream,
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              child: Column(
                children: [
                  _rise(
                    _seg(0.02, 0.30),
                    Image.asset(
                      'assets/images/logo-transparent.png',
                      height: 118,
                    ),
                  ),
                  _rise(
                    _seg(0.10, 0.38),
                    Text('قُمرية', style: head(54, plum)),
                  ),
                  _rise(
                    _seg(0.18, 0.44),
                    const Text(
                      'G O M R I Y A',
                      style: TextStyle(
                        color: Color(0xFF966432),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 3,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _rise(
                    _seg(0.34, 0.60),
                    Text(
                      'قطعتك البتحبيها، تصلك لحد عندك',
                      style: head(27, plum),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _rise(
                    _seg(0.42, 0.66),
                    const Text(
                      'اختاري من شي إن، وخلّي الباقي علينا',
                      style: TextStyle(color: muted, fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _rise(
                    _seg(0.50, 0.78),
                    ElevatedButton(
                      onPressed: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              store.loggedIn ? const Shell() : const AuthPage(),
                        ),
                      ),
                      child: const Text('ابدئي التسوق'),
                    ),
                    dy: 34,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool register = true, busy = false, obscure = true;
  final nameC = TextEditingController(),
      emailC = TextEditingController(),
      phoneC = TextEditingController(),
      passC = TextEditingController();
  final form = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    emailC.text = store.email;
  }

  Future<void> forgotPassword() async {
    final email = emailC.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      snack(context, 'اكتبي بريدك الإلكتروني أولاً');
      return;
    }
    setState(() => busy = true);
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (!mounted) return;
      snack(
        context,
        'لو البريد مسجل عندنا، حيصلك رابط لتعيين كلمة سر جديدة. راجعي بريدك الإلكتروني',
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      snack(
        context,
        e.message.contains('sending') || e.message.contains('email')
            ? 'تعذر إرسال رابط الاستعادة حالياً، حاولي بعد قليل أو تواصلي مع الدعم الفني'
            : 'تعذر إرسال رابط الاستعادة، حاولي مرة أخرى',
      );
    } catch (_) {
      if (mounted) {
        snack(context, 'تعذر الاتصال، تأكدي من الإنترنت وحاولي مرة أخرى');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    final email = emailC.text.trim();
    try {
      final auth = Supabase.instance.client.auth;
      if (register) {
        final res = await auth.signUp(
          email: email,
          password: passC.text,
          data: {'full_name': nameC.text.trim(), 'phone': phoneC.text.trim()},
        );
        store
          ..name = nameC.text.trim()
          ..email = email
          ..phone = phoneC.text.trim();
        if (res.session == null) {
          await store.save();
          if (!mounted) return;
          snack(
            context,
            'أرسلنا رابط تأكيد إلى بريدك الإلكتروني. أكّدي حسابك ثم سجّلي دخولك، وكوبونك الترحيبي بانتظارك.',
          );
          setState(() {
            register = false;
            busy = false;
          });
          return;
        }
        await _syncProfile();
      } else {
        await auth.signInWithPassword(email: email, password: passC.text);
        store.email = email;
        await _syncProfile(fetch: true);
      }
      store.loggedIn = true;
      if (store.points == 0) store.points = 250;
      await store.save();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Shell()),
      );
    } on AuthException catch (e) {
      if (mounted) snack(context, _authMsg(e.message));
    } catch (_) {
      if (mounted) {
        snack(context, 'تعذر الاتصال، تأكدي من الإنترنت وحاولي مرة أخرى');
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _syncProfile({bool fetch = false}) async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      final db = Supabase.instance.client.from('profiles');
      if (fetch) {
        final row = await db.select().eq('id', uid).maybeSingle();
        if (row != null) {
          store.name = (row['full_name'] ?? store.name).toString();
          store.phone = (row['phone'] ?? store.phone).toString();
          store.points = (row['points'] as num?)?.toInt() ?? store.points;
          return;
        }
      }
      await db.upsert({
        'id': uid,
        'full_name': store.name,
        'email': store.email,
        'phone': store.phone,
        'points': store.points,
      });
    } catch (_) {}
  }

  String _authMsg(String m) {
    if (m.contains('Error sending confirmation email') ||
        m.contains('sending')) {
      return 'تعذر إرسال إيميل التأكيد حالياً، حاولي بعد قليل أو تواصلي مع الدعم الفني';
    }
    if (m.contains('already registered'))
      return 'هذا البريد مسجل من قبل، سجّلي دخولك';
    if (m.contains('Invalid login')) return 'البريد أو كلمة المرور غير صحيحة';
    if (m.contains('Email not confirmed')) {
      return 'حسابك لم يُؤكد بعد، راجعي بريدك واضغطي رابط التأكيد';
    }
    if (m.contains('Password'))
      return 'كلمة المرور قصيرة، اختاري 8 أحرف على الأقل';
    return 'حدث خطأ، حاولي مرة أخرى';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Image.asset(
                    'assets/images/logo-transparent.png',
                    height: 110,
                  ),
                ),
                Text(
                  register ? 'أهلاً بيك في قُمرية' : 'مرحباً بعودتك',
                  style: head(30, plum),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                const Text(
                  'حسابك يحفظ طلباتك وعناوينك وكوبوناتك',
                  style: TextStyle(color: muted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                if (register) ...[
                  _field(
                    nameC,
                    'الاسم الكامل',
                    Icons.person_outline,
                    v: (s) => (s == null || s.trim().length < 3)
                        ? 'اكتبي اسمك الكامل'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                _field(
                  emailC,
                  'البريد الإلكتروني',
                  Icons.mail_outline,
                  keyboard: TextInputType.emailAddress,
                  v: (s) => (s == null || !s.contains('@') || !s.contains('.'))
                      ? 'اكتبي بريداً إلكترونياً صحيحاً'
                      : null,
                ),
                const SizedBox(height: 14),
                if (register) ...[
                  _field(
                    phoneC,
                    'رقم التلفون',
                    Icons.phone_outlined,
                    keyboard: TextInputType.phone,
                    v: (s) => (s == null || s.trim().length < 9)
                        ? 'اكتبي رقم تلفون صحيح'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                TextFormField(
                  controller: passC,
                  obscureText: obscure,
                  validator: (s) =>
                      (s == null || s.length < 8) ? '8 أحرف على الأقل' : null,
                  decoration: InputDecoration(
                    labelText: 'كلمة المرور',
                    prefixIcon: const Icon(Icons.lock_outline, color: plum),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure ? Icons.visibility_off : Icons.visibility,
                        color: muted,
                      ),
                      onPressed: () => setState(() => obscure = !obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                ElevatedButton(
                  onPressed: busy ? null : submit,
                  child: busy
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.4,
                          ),
                        )
                      : Text(register ? 'إنشاء الحساب' : 'تسجيل الدخول'),
                ),
                if (register) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'بنرسل ليك رابط تأكيد على بريدك الإلكتروني',
                    style: TextStyle(color: muted),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (!register)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: busy ? null : forgotPassword,
                      child: const Text(
                        'نسيت كلمة السر؟',
                        style: TextStyle(
                          color: plum,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: () => setState(() => register = !register),
                  child: Text(
                    register ? 'عندك حساب؟ سجّلي دخولك' : 'جديدة؟ أنشئي حسابك',
                    style: const TextStyle(
                      color: plum,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    String? Function(String?)? v,
  }) {
    return TextFormField(
      controller: c,
      keyboardType: keyboard,
      validator: v,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: plum),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      const HomePage(),
      const CartPage(),
      const OrdersPage(),
      const AccountPage(),
    ];
    return Scaffold(
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        backgroundColor: Colors.white,
        indicatorColor: soft,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_bag_outlined),
            label: 'السلة',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            label: 'طلباتي',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'حسابي',
          ),
        ],
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final codeC = TextEditingController();
  bool busy = false;
  Future<void> openCode() async {
    final t = codeC.text.trim();
    if (t.length < 5) {
      snack(context, 'الصقي كود القطعة أو رابطها أولاً');
      return;
    }
    setState(() => busy = true);
    try {
      Map? d;
      try {
        final res = await Supabase.instance.client.functions
            .invoke('resolve-product', body: {'input': t})
            .timeout(const Duration(seconds: 12));
        final data = res.data;
        if (data is Map &&
            '${data['title'] ?? ''}'.isNotEmpty &&
            '${data['image'] ?? ''}'.startsWith('http') &&
            ((data['priceSar'] as num?) ?? 0) > 0) {
          d = data;
        }
      } catch (_) {
        d = null;
      }
      if (d == null) {
        if (!mounted) return;
        d = await Navigator.push<Map<String, dynamic>>(
          context,
          MaterialPageRoute(builder: (_) => SheinResolverPage(input: t)),
        );
      }
      if (d == null) throw Exception('not_resolved');
      final sizes = (d['sizes'] as List?)?.cast<String>() ?? <String>[];
      final colors = (d['colors'] as List?)?.cast<String>() ?? <String>[];
      final product = Product(
        'shein-${d['goodsId'] ?? t}',
        '${d['title']}',
        colors.isEmpty
            ? 'قطعة من شي إن، اختاري المقاس المناسب'
            : 'الألوان المتاحة: ${colors.join('، ')}',
        '${d['image']}',
        (d['priceSar'] as num),
        sizes: sizes.isEmpty ? const ['S', 'M', 'L', 'XL', '2XL'] : sizes,
        colors: colors,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProductPage(product: product)),
      );
    } catch (_) {
      if (mounted) {
        snack(
          context,
          'ما قدرنا نجيب القطعة، تأكدي من الرابط أو الكود وحاولي مرة أخرى',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Stack(
          children: [
            Image.asset(
              'assets/images/hero.webp',
              height: 520,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.45, 1.0],
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.55),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              right: 20,
              child: Text('قُمرية', style: head(34, Colors.white)),
            ),
            Positioned(
              bottom: 24,
              right: 20,
              left: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'قطعتك البتحبيها،\nتصلك لحد عندك',
                    style: head(34, Colors.white),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'اختاري من شي إن، وخلّي الباقي علينا',
                    style: TextStyle(color: Color(0xFFFFE9D6), fontSize: 16),
                  ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: codeC,
                decoration: const InputDecoration(
                  hintText: 'الصقي كود القطعة أو رابطها',
                  prefixIcon: Icon(Icons.link, color: plum),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: busy ? null : openCode,
                child: busy
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('بنجيب قطعتك...'),
                        ],
                      )
                    : const Text('شوفي قطعتك'),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                children: [
                  for (final (i, c) in [
                    'فساتين',
                    'عبايات',
                    'مناسبات',
                    'يومي',
                  ].indexed)
                    RiseIn(
                      index: i,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: line),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14B06242),
                              blurRadius: 10,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 9,
                        ),
                        child: Text(
                          c,
                          style: const TextStyle(
                            color: plum,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              Text('قطع تعجبك', style: head(24, plum)),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.62,
                ),
                itemCount: catalogue.length,
                itemBuilder: (_, i) {
                  final p = catalogue[i];
                  return RiseIn(
                    index: i,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProductPage(product: p),
                        ),
                      ),
                      child: Card(
                        elevation: 3,
                        shadowColor: const Color(0x26B06242),
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: const BorderSide(color: line),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Image.asset(p.image, fit: BoxFit.cover),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${fmt(p.priceSar)} ريالاً',
                                    style: const TextStyle(
                                      color: plum,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ProductPage extends StatefulWidget {
  final Product product;
  const ProductPage({super.key, required this.product});
  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  late String size = widget.product.sizes.contains('M')
      ? 'M'
      : widget.product.sizes.first;
  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final fav = store.favourites.contains(p.id);
    return Scaffold(
      appBar: AppBar(title: Text(p.name, style: head(20))),
      body: ListView(
        children: [
          productImage(p, height: 480, width: double.infinity),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.name,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${fmt(p.priceSar)} ريالاً',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: plum,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        fav ? Icons.favorite : Icons.favorite_border,
                        color: terracotta,
                      ),
                      onPressed: () async {
                        fav
                            ? store.favourites.remove(p.id)
                            : store.favourites.add(p.id);
                        await store.save();
                        setState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(p.desc, style: const TextStyle(color: muted, height: 1.7)),
                const SizedBox(height: 20),
                Text('المقاس', style: head(20, plum)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final s in p.sizes)
                      ChoiceChip(
                        label: Text(
                          s,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: size == s ? Colors.white : ink,
                          ),
                        ),
                        selected: size == s,
                        selectedColor: plum,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: line),
                        onSelected: (_) => setState(() => size = s),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: line),
                  ),
                  child: const ListTile(
                    leading: Icon(Icons.support_agent, color: plum),
                    title: Text(
                      'محتارة في المقاس؟',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('الدعم الفني يساعدك تختاري المقاس المناسب'),
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: () {
                    store.addToCart(p, size);
                    snack(context, 'أُضيفت إلى سلتك');
                    Navigator.pop(context);
                  },
                  child: const Text('أضيفي للسلة'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CartPage extends StatefulWidget {
  const CartPage({super.key});
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final couponC = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, _) => Scaffold(
        appBar: AppBar(title: Text('سلة التسوق', style: head(24, plum))),
        body: store.cart.isEmpty
            ? const Center(
                child: Text(
                  'سلتك فارغة، اختاري قطعة تعجبك',
                  style: TextStyle(color: muted, fontSize: 17),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  for (var i = 0; i < store.cart.length; i++)
                    Card(
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: line),
                      ),
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child:
                              ('${store.cart[i]['image']}').startsWith('http')
                              ? Image.network(
                                  store.cart[i]['image'],
                                  width: 54,
                                  height: 64,
                                  fit: BoxFit.cover,
                                )
                              : Image.asset(
                                  store.cart[i]['image'],
                                  width: 54,
                                  height: 64,
                                  fit: BoxFit.cover,
                                ),
                        ),
                        title: Text(
                          '${store.cart[i]['name']}، مقاس ${store.cart[i]['size']}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${store.cart[i]['priceSar']} ريالاً × ${store.cart[i]['qty']}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: terracotta,
                          ),
                          onPressed: () {
                            store.cart.removeAt(i);
                            store.save();
                          },
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: couponC,
                          decoration: const InputDecoration(
                            hintText: 'كود الكوبون',
                            prefixIcon: Icon(
                              Icons.local_offer_outlined,
                              color: plum,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: terracotta,
                        ),
                        onPressed: () {
                          final c = couponC.text.trim().toUpperCase();
                          if (c == 'GMR15') {
                            store.coupon = c;
                            store.save();
                            snack(context, 'طُبّق خصم 15% على قطعتك');
                          } else {
                            snack(context, 'هذا الكوبون غير صالح');
                          }
                        },
                        child: const Text('تطبيق'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _row('قيمة القطع', '${fmt(store.cartSar)} ريالاً'),
                  _row('الشحن والتوصيل', '${fmt(store.shipSar)} ريالاً'),
                  _row('رسوم الخدمة', '${fmt(store.serviceSar)} ريالاً'),
                  if (store.discountSar > 0)
                    _row(
                      'خصم الكوبون',
                      '- ${fmt(store.discountSar)} ريالاً',
                      color: terracotta,
                    ),
                  const Divider(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'المبلغ المستحق',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${fmt(store.totalSdg)} جنيه',
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                          color: plum,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'سعر نهائي ثابت، لا يتغير بعد الدفع',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PaymentPage()),
                    ),
                    child: const Text('إتمام الطلب والدفع ببنكك'),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _row(String a, String b, {Color color = ink}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(a, style: const TextStyle(color: muted, fontSize: 16)),
        Text(
          b,
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class PaymentPage extends StatefulWidget {
  const PaymentPage({super.key});
  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  String? notice;
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('الدفع ببنكك', style: head(24, plum))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            elevation: 0,
            color: plum,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  const Text(
                    'المبلغ المستحق',
                    style: TextStyle(color: Color(0xFFFFE9D6), fontSize: 16),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${fmt(store.totalSdg)} جنيه',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'حوّلي إلى حساب قُمرية في بنك الخرطوم',
                    style: TextStyle(color: Color(0xFFF3D9E4)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _step(1, 'حوّلي المبلغ', 'من تطبيق بنكك إلى حساب قُمرية'),
          _step(2, 'ارفعي إشعار التحويل', 'صورة واضحة للمبلغ ورقم العملية'),
          _step(3, 'استلمي تأكيد الطلب', 'بنرسل ليك رقم الطلب وموعد التوصيل'),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              foregroundColor: plum,
              side: const BorderSide(color: plum),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            icon: const Icon(Icons.upload_file),
            label: Text(
              notice == null ? 'رفع إشعار التحويل' : 'تم اختيار الإشعار',
            ),
            onPressed: () async {
              final f = await ImagePicker().pickImage(
                source: ImageSource.gallery,
              );
              if (f != null) setState(() => notice = f.path);
            },
          ),
          if (notice != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(File(notice!), height: 180, fit: BoxFit.cover),
            ),
          ],
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: busy
                ? null
                : () async {
                    if (notice == null) {
                      snack(context, 'ارفعي إشعار التحويل أولاً');
                      return;
                    }
                    setState(() => busy = true);
                    final order = await store.placeOrder(notice);
                    if (!context.mounted) return;
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const Shell()),
                    );
                    snack(
                      context,
                      'استلمنا طلبك رقم ${order['no']}، بنأكد الدفع ونبدأ تجهيزه',
                    );
                  },
            child: const Text('تأكيد الطلب'),
          ),
        ],
      ),
    );
  }

  Widget _step(int n, String t, String s) => ListTile(
    leading: CircleAvatar(
      backgroundColor: soft,
      child: Text(
        '$n',
        style: const TextStyle(color: plum, fontWeight: FontWeight.w700),
      ),
    ),
    title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(s),
  );
}

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});
  static const stages = [
    ('تم تأكيد الطلب', 'استلمنا دفعك وبدأنا تجهيز طلبك'),
    ('تم شراء القطع', 'قطعك في طريقها إلى مستودع الشحن'),
    ('وصلت جدة', 'تم استلام الطرد ووزنه'),
    ('في الطريق إلى السودان', 'بنعلمك عند وصول الشحنة'),
    ('خرجت للتوصيل', 'المندوبة حتتواصل معاك قبل الوصول'),
  ];
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, _) => Scaffold(
        appBar: AppBar(title: Text('طلباتي', style: head(26, plum))),
        body: store.orders.isEmpty
            ? const Center(
                child: Text(
                  'لا توجد طلبات بعد',
                  style: TextStyle(color: muted, fontSize: 17),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  for (final o in store.orders) ...[
                    Card(
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: const BorderSide(color: line),
                      ),
                      child: ListTile(
                        title: Text(
                          'طلب رقم ${o['no']}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${o['items']}\n${fmt(o['totalSdg'] as num)} جنيه',
                        ),
                        isThreeLine: true,
                        trailing: Text(
                          o['status'],
                          style: const TextStyle(
                            color: gold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < stages.length; i++)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: i <= (o['stage'] as int)
                              ? gold
                              : soft,
                          child: i <= (o['stage'] as int)
                              ? const Icon(Icons.check, color: Colors.white)
                              : Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    color: plum,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                        title: Text(
                          stages[i].$1,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(stages[i].$2),
                      ),
                    const SizedBox(height: 20),
                  ],
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      foregroundColor: plum,
                      side: const BorderSide(color: line),
                      backgroundColor: soft,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    icon: const Icon(Icons.support_agent),
                    label: const Text('الدعم الفني'),
                    onPressed: () =>
                        snack(context, 'الدعم الفني يرد خلال ساعات العمل'),
                  ),
                ],
              ),
      ),
    );
  }
}

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, _) => Scaffold(
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              color: plum,
              padding: EdgeInsets.fromLTRB(
                20,
                MediaQuery.of(context).padding.top + 20,
                20,
                54,
              ),
              child: Row(
                children: [
                  Image.asset('assets/images/logo-transparent.png', height: 74),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.name.isEmpty ? 'عميلة قُمرية' : store.name,
                        style: head(24, Colors.white),
                      ),
                      const Text(
                        'عضوة قُمرية الذهبية',
                        style: TextStyle(color: Color(0xFFFFE1BE)),
                      ),
                      Text(
                        store.email,
                        style: const TextStyle(color: Color(0xFFF0DCE8)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -34),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                    side: const BorderSide(color: line),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _stat('${fmt(store.points)}', 'نقاطي'),
                        _stat('3', 'كوبوناتي'),
                        _stat('${store.orders.length}', 'طلباتي'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                children: [
                  _tile(
                    context,
                    Icons.badge_outlined,
                    'بياناتي',
                    '${store.name}، ${store.phone}',
                    null,
                  ),
                  _tile(
                    context,
                    Icons.location_on_outlined,
                    'عناويني',
                    'أم درمان، حي المهندسين',
                    null,
                  ),
                  _tile(
                    context,
                    Icons.straighten,
                    'مقاساتي',
                    'عباية متوسط، فستان كبير، حذاء 39',
                    null,
                  ),
                  _tile(
                    context,
                    Icons.local_offer_outlined,
                    'كوبوناتي',
                    'خصومات محفوظة في حسابك',
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CouponsPage()),
                    ),
                  ),
                  _tile(
                    context,
                    Icons.favorite_border,
                    'المفضلة',
                    '${store.favourites.length} قطعة محفوظة',
                    null,
                  ),
                  _tile(
                    context,
                    Icons.lock_outline,
                    'تغيير كلمة السر',
                    'حدّثي كلمة سر حسابك',
                    () => _changePassword(context),
                  ),
                  _tile(
                    context,
                    Icons.support_agent,
                    'الدعم الفني',
                    'رد خلال ساعات العمل',
                    () => snack(context, 'الدعم الفني يرد خلال ساعات العمل'),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text('سياسات قُمرية', style: head(21, plum)),
                  ),
                  const SizedBox(height: 8),
                  for (final doc in allPolicies)
                    _tile(
                      context,
                      Icons.description_outlined,
                      doc.title,
                      '',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => PolicyPage(doc: doc)),
                      ),
                    ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: terracotta,
                      side: const BorderSide(color: line),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.logout),
                    label: const Text('تسجيل الخروج'),
                    onPressed: () async {
                      try {
                        await Supabase.instance.client.auth.signOut();
                      } catch (_) {}
                      store.loggedIn = false;
                      await store.save();
                      if (!context.mounted) return;
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(builder: (_) => const AuthPage()),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const ChangePasswordSheet(),
    );
    if (changed == true && context.mounted) {
      snack(context, 'اتغيرت كلمة السر بنجاح');
    }
  }

  Widget _stat(String v, String l) => Column(
    children: [
      Text(
        v,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: plum,
        ),
      ),
      Text(l, style: const TextStyle(color: muted)),
    ],
  );

  Widget _tile(
    BuildContext c,
    IconData icon,
    String t,
    String s,
    VoidCallback? onTap,
  ) => Card(
    elevation: 0,
    color: Colors.white,
    margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: line),
    ),
    child: ListTile(
      leading: Icon(icon, color: plum),
      title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: s.isEmpty ? null : Text(s),
      trailing: onTap == null
          ? null
          : const Icon(Icons.chevron_left, color: muted),
      onTap: onTap,
    ),
  );
}

class ChangePasswordSheet extends StatefulWidget {
  const ChangePasswordSheet({super.key});
  @override
  State<ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<ChangePasswordSheet> {
  final form = GlobalKey<FormState>();
  final currentC = TextEditingController();
  final newC = TextEditingController();
  final confirmC = TextEditingController();
  bool busy = false;
  bool obscureCurrent = true, obscureNew = true, obscureConfirm = true;

  @override
  void dispose() {
    currentC.dispose();
    newC.dispose();
    confirmC.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final auth = Supabase.instance.client.auth;
    final email = auth.currentUser?.email ?? store.email.trim();
    if (email.isEmpty || auth.currentUser == null) {
      snack(context, 'انتهت جلستك، سجّلي دخولك مرة أخرى ثم حاولي');
      return;
    }
    setState(() => busy = true);
    try {
      // Verify the current password before allowing the change.
      try {
        await auth.signInWithPassword(email: email, password: currentC.text);
      } on AuthException catch (e) {
        if (!mounted) return;
        snack(
          context,
          e.message.contains('Invalid login')
              ? 'كلمة السر الحالية غير صحيحة'
              : 'تعذر التحقق من كلمة السر الحالية، حاولي مرة أخرى',
        );
        return;
      }
      await auth.updateUser(UserAttributes(password: newC.text));
      if (!mounted) return;
      Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (!mounted) return;
      final m = e.message;
      snack(
        context,
        m.contains('same') || m.contains('different')
            ? 'كلمة السر الجديدة لازم تكون مختلفة عن الحالية'
            : m.contains('Password') || m.contains('weak')
            ? 'كلمة السر الجديدة ضعيفة، اختاري 8 أحرف على الأقل'
            : m.contains('session') || m.contains('JWT')
            ? 'انتهت جلستك، سجّلي دخولك مرة أخرى ثم حاولي'
            : 'تعذر تغيير كلمة السر، حاولي مرة أخرى',
      );
    } catch (_) {
      if (mounted) {
        snack(context, 'تعذر الاتصال، تأكدي من الإنترنت وحاولي مرة أخرى');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _passwordField(
    TextEditingController c,
    String label,
    bool obscure,
    VoidCallback toggle,
    String? Function(String?) validator,
  ) {
    return TextFormField(
      controller: c,
      obscureText: obscure,
      validator: validator,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.lock_outline, color: plum),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_off : Icons.visibility,
            color: muted,
          ),
          onPressed: toggle,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          14,
          24,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: line,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text('تغيير كلمة السر', style: head(27, plum)),
                const SizedBox(height: 6),
                const Text(
                  'اكتبي كلمة سرك الحالية، وبعدها اختاري كلمة سر جديدة',
                  style: TextStyle(color: muted, fontSize: 15),
                ),
                const SizedBox(height: 22),
                _passwordField(
                  currentC,
                  'كلمة السر الحالية',
                  obscureCurrent,
                  () => setState(() => obscureCurrent = !obscureCurrent),
                  (s) => (s == null || s.isEmpty)
                      ? 'اكتبي كلمة سرك الحالية'
                      : null,
                ),
                const SizedBox(height: 14),
                _passwordField(
                  newC,
                  'كلمة السر الجديدة',
                  obscureNew,
                  () => setState(() => obscureNew = !obscureNew),
                  (s) {
                    if (s == null || s.length < 8) {
                      return '8 أحرف على الأقل';
                    }
                    if (s == currentC.text) {
                      return 'اختاري كلمة سر مختلفة عن الحالية';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                _passwordField(
                  confirmC,
                  'تأكيد كلمة السر الجديدة',
                  obscureConfirm,
                  () => setState(() => obscureConfirm = !obscureConfirm),
                  (s) => s != newC.text ? 'كلمتا السر غير متطابقتين' : null,
                ),
                const SizedBox(height: 22),
                ElevatedButton(
                  onPressed: busy ? null : submit,
                  child: busy
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.4,
                          ),
                        )
                      : const Text('حفظ كلمة السر الجديدة'),
                ),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text(
                    'إلغاء',
                    style: TextStyle(color: plum, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CouponsPage extends StatelessWidget {
  const CouponsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final coupons = [
      ('أهلاً بيك', 'خصم 15% على أول طلب', 'ينتهي بعد 6 أيام', 'GMR15', true),
      (
        'عيد ميلادك',
        'خصم 20% على الفساتين',
        'ينتهي بعد 12 يوماً',
        'BDAY20',
        false,
      ),
      (
        'شحن علينا',
        'شحن مجاني لطلب فوق 300 ريال',
        'ينتهي بعد 20 يوماً',
        'FREE300',
        false,
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text('كوبوناتي', style: head(26, plum))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'خصومات محفوظة في حسابك، جاهزة عند الدفع',
            style: TextStyle(color: muted, fontSize: 16),
          ),
          const SizedBox(height: 18),
          for (final c in coupons)
            Card(
              elevation: 0,
              color: c.$5 ? plum : Colors.white,
              margin: const EdgeInsets.only(bottom: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: const BorderSide(color: line),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.all(18),
                title: Text(c.$1, style: head(22, c.$5 ? Colors.white : ink)),
                subtitle: Text(
                  '${c.$2}\n${c.$3}',
                  style: TextStyle(
                    color: c.$5 ? const Color(0xFFFFE1BE) : muted,
                    height: 1.6,
                  ),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.$5 ? Colors.white : soft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    c.$4,
                    style: const TextStyle(
                      color: plum,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          Card(
            elevation: 0,
            color: soft,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: ListTile(
              leading: const Icon(Icons.stars, color: gold),
              title: Text('نقاطك بتزيد مع كل طلب', style: head(19, plum)),
              subtitle: Text(
                'عندك ${fmt(store.points)} نقطة، وكل 100 نقطة تتحول لكوبون خصم جديد',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PolicyPage extends StatelessWidget {
  final PolicyDoc doc;
  const PolicyPage({super.key, required this.doc});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(doc.title, style: head(23, plum))),
      body: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Center(
            child: Image.asset(
              'assets/images/logo-transparent.png',
              height: 84,
            ),
          ),
          const SizedBox(height: 8),
          Text(doc.title, style: head(28, plum), textAlign: TextAlign.center),
          const SizedBox(height: 18),
          for (final s in doc.sections) ...[
            Text(s.$1, style: head(20, plum)),
            const SizedBox(height: 6),
            Text(
              s.$2,
              style: const TextStyle(fontSize: 16, height: 1.9, color: ink),
            ),
            const SizedBox(height: 18),
          ],
          if (doc.title == 'عن قُمرية') ...[
            const SizedBox(height: 26),
            const Center(
              child: Text(
                'JaLaL',
                style: TextStyle(color: Color(0xFFC9B8B2), fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
