import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'policies.dart';
import 'resolver.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:video_player/video_player.dart';

import 'bankak_ocr.dart';
import 'points.dart';
import 'i18n.dart';
import 'coupons.dart';
import 'order_items.dart';
import 'referral.dart';
import 'splash_rotation.dart';
import 'apple_map.dart';
import 'address_geo.dart';

const plum = Color(0xFF5C2440);
const terracotta = Color(0xFFB06242);
const rose = Color(0xFFC98D7E);
const slate = Color(0xFF607482);
const gold = Color(0xFFC4964A);
const cream = Color(0xFFFFF8F0);
const ink = Color(0xFF3A262C);
const muted = Color(0xFF856C69);
const line = Color(0xFFF0DCCB);
const soft = Color(0xFFFFEFE3);

String fmtSar(num n) {
  final v = n.toDouble();
  final whole = fmt(v.truncate());
  final cents = ((v - v.truncate()) * 100).round().toString().padLeft(2, '0');
  return '$whole.$cents';
}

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
  final List<String> sizes, colors, images;
  final List<Map<String, String>> colorOptions;
  final num? oldPriceSar;
  final double rating;
  final int reviews;
  final String category, tag, goodsId;
  const Product(
    this.id,
    this.name,
    this.desc,
    this.image,
    this.priceSar, {
    this.sizes = const ['S', 'M', 'L', 'XL', '2XL'],
    this.colors = const [],
    this.colorOptions = const [],
    this.images = const [],
    this.oldPriceSar,
    this.rating = 4.8,
    this.reviews = 120,
    this.category = 'فساتين',
    this.tag = '',
    this.goodsId = '',
  });
  String get sheinUrl => goodsId.isNotEmpty
      ? 'https://www.shein.com/sa/product-p-$goodsId.html'
      : id.startsWith('shein-')
      ? 'https://www.shein.com/sa/product-p-${id.substring(6)}.html'
      : '';
  int get discountPct =>
      oldPriceSar == null ? 0 : ((1 - priceSar / oldPriceSar!) * 100).round();
  bool get networkImage => image.startsWith('http');
}

Widget productImage(Product p, {double? height, double? width}) =>
    p.networkImage
    ? Image.network(
        p.image,
        height: height,
        width: width,
        fit: BoxFit.cover,
        cacheWidth: 720,
        frameBuilder: (_, child, frame, wasSync) => wasSync || frame != null
            ? child
            : Container(height: height, color: soft),
        errorBuilder: (_, _, _) => Container(
          height: height,
          color: soft,
          child: const Icon(Icons.image_not_supported_outlined, color: muted),
        ),
      )
    : Image.asset(p.image, height: height, width: width, fit: BoxFit.cover);

Product _p(
  String id,
  String name,
  String img,
  num price,
  num old,
  String cat,
  double rating,
  int reviews,
  String tag,
) {
  final idx = (int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1) - 1;
  final pool = curatedSheinPool.where((e) => e.$3 == cat).toList();
  final curated = pool.isEmpty ? null : pool[idx % pool.length];
  final image = switch (cat) {
    'أحذية' => 'shoes-${idx % 9 + 1}.jpg',
    'شنط' => 'bags-${idx % 9 + 1}.jpg',
    'إكسسوارات' => 'jewellery-${idx % 9 + 1}.jpg',
    _ => img,
  };
  return Product(
    curated == null ? id : 'shein-${curated.$1}',
    curated?.$2 ?? name,
    'قطعة شي إن مختارة، قماش مريح وتشطيب جميل يناسب ذوقك',
    'assets/images/catalog/$image',
    price,
    oldPriceSar: old,
    category: cat,
    rating: rating,
    reviews: reviews,
    tag: tag,
    goodsId: curated?.$1 ?? '',
  );
}

final catalogue = <Product>[
  _p(
    'd1',
    'فستان شيفون عنابي',
    'dresses-1.jpg',
    94,
    139,
    'فساتين',
    4.9,
    842,
    'الأكثر طلباً',
  ),
  _p(
    'd2',
    'فستان ساتان وردي',
    'dresses-2.jpg',
    82,
    120,
    'فساتين',
    4.8,
    631,
    '',
  ),
  _p(
    'd3',
    'فستان سهرة زمردي',
    'dresses-3.jpg',
    118,
    169,
    'فساتين',
    4.9,
    455,
    'جديد',
  ),
  _p('d4', 'فستان ماكسي مشجر', 'dresses-4.jpg', 67, 95, 'فساتين', 4.7, 389, ''),
  _p(
    'd5',
    'فستان مطرز ذهبي',
    'dresses-5.jpg',
    146,
    210,
    'فساتين',
    5.0,
    512,
    'الأكثر طلباً',
  ),
  _p(
    'd6',
    'فستان تول ليلكي',
    'dresses-6.jpg',
    105,
    149,
    'فساتين',
    4.8,
    274,
    '',
  ),
  _p(
    'd7',
    'فستان دانتيل كريمي',
    'dresses-7.jpg',
    98,
    135,
    'فساتين',
    4.7,
    198,
    'جديد',
  ),
  _p(
    'd8',
    'فستان مخمل أخضر',
    'dresses-8.jpg',
    112,
    158,
    'فساتين',
    4.8,
    326,
    '',
  ),
  _p(
    'd9',
    'فستان بليسيه وردي',
    'dresses-9.jpg',
    89,
    124,
    'فساتين',
    4.6,
    167,
    '',
  ),
  _p(
    'a1',
    'عباية سوداء بتطريز ذهبي',
    'abayas-1.jpg',
    129,
    185,
    'عبايات',
    4.9,
    923,
    'الأكثر طلباً',
  ),
  _p(
    'a2',
    'عباية برقوقية أنيقة',
    'abayas-2.jpg',
    119,
    165,
    'عبايات',
    4.8,
    540,
    '',
  ),
  _p('a3', 'عباية بيج عملية', 'abayas-3.jpg', 109, 149, 'عبايات', 4.7, 412, ''),
  _p(
    'a4',
    'عباية خضراء هادئة',
    'abayas-4.jpg',
    115,
    159,
    'عبايات',
    4.8,
    301,
    'جديد',
  ),
  _p(
    'a5',
    'عباية عنابية مطرزة',
    'abayas-5.jpg',
    135,
    189,
    'عبايات',
    4.9,
    468,
    '',
  ),
  _p(
    'a6',
    'عباية بيضاء راقية',
    'abayas-6.jpg',
    125,
    175,
    'عبايات',
    4.7,
    233,
    '',
  ),
  _p(
    'a7',
    'عباية زرقاء غبارية',
    'abayas-7.jpg',
    112,
    154,
    'عبايات',
    4.6,
    189,
    '',
  ),
  _p(
    'a8',
    'عباية بنية منقوشة',
    'abayas-8.jpg',
    118,
    162,
    'عبايات',
    4.7,
    256,
    '',
  ),
  _p(
    'a9',
    'عباية وردية بحزام',
    'abayas-9.jpg',
    122,
    169,
    'عبايات',
    4.8,
    344,
    'جديد',
  ),
  _p(
    's1',
    'حذاء كعب ذهبي',
    'accessories-1.jpg',
    74,
    109,
    'أحذية',
    4.8,
    421,
    'الأكثر طلباً',
  ),
  _p(
    's2',
    'حذاء رياضي أبيض',
    'accessories-2.jpg',
    85,
    119,
    'أحذية',
    4.7,
    388,
    '',
  ),
  _p('b1', 'شنطة يد بيج', 'accessories-3.jpg', 92, 135, 'شنط', 4.9, 502, ''),
  _p(
    'b2',
    'كلاتش سهرة برقوقي',
    'accessories-4.jpg',
    58,
    84,
    'شنط',
    4.6,
    176,
    '',
  ),
  _p(
    'j1',
    'طقم لؤلؤ أنيق',
    'accessories-5.jpg',
    46,
    72,
    'إكسسوارات',
    4.9,
    614,
    'الأكثر طلباً',
  ),
  _p(
    'j2',
    'ساعة وسوار ذهبي',
    'accessories-6.jpg',
    99,
    149,
    'إكسسوارات',
    4.8,
    297,
    'جديد',
  ),
  _p(
    's3',
    'صندل مطرز مريح',
    'accessories-7.jpg',
    52,
    76,
    'أحذية',
    4.6,
    143,
    '',
  ),
  _p(
    'b3',
    'شنطة كبيرة عملية',
    'accessories-8.jpg',
    88,
    126,
    'شنط',
    4.7,
    264,
    '',
  ),
  _p(
    'j3',
    'إكسسوارات شعر كريستال',
    'accessories-9.jpg',
    29,
    45,
    'إكسسوارات',
    4.7,
    731,
    '',
  ),
  _p(
    'k1',
    'فستان بناتي وردي',
    'kids-1.jpg',
    64,
    92,
    'أطفال',
    4.9,
    356,
    'الأكثر طلباً',
  ),
  _p('k2', 'طقم أولادي بيج', 'kids-2.jpg', 78, 110, 'أطفال', 4.7, 198, ''),
  _p('k3', 'رومبر بيبي محبوك', 'kids-3.jpg', 42, 63, 'أطفال', 4.8, 287, ''),
  _p('k4', 'فستان بناتي مشجر', 'kids-4.jpg', 57, 81, 'أطفال', 4.7, 164, 'جديد'),
  _p('k5', 'حذاء أطفال أبيض', 'kids-5.jpg', 49, 69, 'أطفال', 4.6, 221, ''),
  _p('k6', 'طقم تنورة تول', 'kids-6.jpg', 61, 88, 'أطفال', 4.8, 175, ''),
  _p('k7', 'طقم جينز أولادي', 'kids-7.jpg', 72, 99, 'أطفال', 4.7, 132, ''),
  _p('k8', 'طقم بطانية بيبي', 'kids-8.jpg', 54, 79, 'أطفال', 4.9, 243, ''),
  _p('k9', 'فستان بناتي مطرز', 'kids-9.jpg', 69, 97, 'أطفال', 4.8, 189, 'جديد'),
];

// ---------- Premium design components ----------
const plumGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFFC65D8F), Color(0xFF8E2A5F), plum, Color(0xFF7A3B2E)],
  stops: [0, 0.35, 0.7, 1],
);
const goldGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFFFFD98A), Color(0xFFE3B86B), Color(0xFFB07E35)],
);

class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const Pressable({super.key, required this.child, this.onTap});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTapDown: (_) => setState(() => down = true),
    onTapUp: (_) => setState(() => down = false),
    onTapCancel: () => setState(() => down = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: down ? 0.96 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

class _Confetti extends StatelessWidget {
  const _Confetti();
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 2600),
    curve: Curves.easeOut,
    builder: (_, t, _) => CustomPaint(painter: _ConfettiPainter(t)),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    const colors = [Colors.amber, Colors.white, Color(0xFFFFB3C7), Color(0xFF9BE7C4), Color(0xFFFFD166)];
    for (var i = 0; i < 70; i++) {
      final x = (i * 47 % 100) / 100 * size.width;
      final y = ((i * 31 % 100) / 100 + t * (0.25 + (i % 5) * 0.08)) % 1 * size.height;
      final paint = Paint()..color = colors[i % colors.length].withValues(alpha: 0.9);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 6 + i);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 7, height: 3), const Radius.circular(2)),
        paint,
      );
      canvas.restore();
    }
  }
  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

class _SurpriseWheel extends StatelessWidget {
  const _SurpriseWheel({required this.spinning, required this.kind});
  final bool spinning;
  final String kind;
  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: spinning ? 6 : 0,
    duration: const Duration(milliseconds: 2200),
    curve: Curves.easeOutCubic,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.92, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        width: 158,
        height: 158,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const SweepGradient(
            colors: [Color(0xFFFFD166), Color(0xFFEF476F), Color(0xFF8E2A6B), Color(0xFF06D6A0), Color(0xFFFFD166)],
          ),
          border: Border.all(color: Colors.white, width: 6),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: Center(
          child: Container(
            width: 92,
            height: 92,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Icon(
              switch (kind) {
                'box' => Icons.redeem_rounded,
                'scratch' => Icons.style_rounded,
                'flash' => Icons.flash_on_rounded,
                _ => Icons.casino_rounded,
              },
              color: plum,
              size: 42,
            ),
          ),
        ),
      ),
    ),
  );
}


class GradientButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool busy;
  const GradientButton(
    this.label, {
    super.key,
    this.icon,
    this.onTap,
    this.busy = false,
  });
  @override
  Widget build(BuildContext context) => Pressable(
    onTap: busy ? null : onTap,
    child: Container(
      height: 58,
      decoration: BoxDecoration(
        gradient: plumGradient,
        borderRadius: BorderRadius.circular(19),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D5C2440),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Center(
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: const Color(0xFFFFE1BE), size: 21),
                    const SizedBox(width: 9),
                  ],
                  TrText(
                    label,
                    style: TextStyle(
                      fontFamily: isEnglish ? 'Jakarta' : 'Cairo',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
      ),
    ),
  );
}

class Shimmer extends StatefulWidget {
  final double height, radius;
  const Shimmer({super.key, this.height = 16, this.radius = 10});
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Container(
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        gradient: LinearGradient(
          begin: Alignment(-1 + 2 * _c.value, 0),
          end: Alignment(1 + 2 * _c.value, 0),
          colors: const [
            Color(0xFFF1E4DA),
            Color(0xFFFBF6EF),
            Color(0xFFF1E4DA),
          ],
        ),
      ),
    ),
  );
}

/// Animated gomriya dove: perches on its branch, crouches, takes off
/// with fast wing-flaps along a flight arc shedding feather particles,
/// glides, then lands back. Transparent logo, no squares.
class AnimatedDove extends StatefulWidget {
  final double size;
  final bool flying;
  const AnimatedDove({super.key, this.size = 90, this.flying = false});
  @override
  State<AnimatedDove> createState() => _AnimatedDoveState();
}

class _AnimatedDoveState extends State<AnimatedDove>
    with SingleTickerProviderStateMixin {
  final _rng = math.Random();
  // Natural rhythm: long, irregular perch (6-15s, different every cycle
  // and every instance), then one unhurried flight (~3.4s). Never a fast
  // mechanical repeat.
  double _perchSecs = 8;
  double _flightSecs = 3.8;
  double _loopW = 1, _loopH = 1;
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 11))
        ..addStatusListener((st) {
          if (st == AnimationStatus.completed && mounted) _nextCycle();
        });
  double get _perchEnd => _perchSecs / (_perchSecs + _flightSecs);
  void _nextCycle() {
    _perchSecs = 6 + _rng.nextDouble() * 9;
    _flightSecs = 3.2 + _rng.nextDouble() * 1.5;
    _loopW = 0.85 + _rng.nextDouble() * 0.35;
    _loopH = 0.85 + _rng.nextDouble() * 0.4;
    _c.duration = Duration(
      milliseconds: ((_perchSecs + _flightSecs) * 1000).round(),
    );
    _c.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _perchSecs = 5 + _rng.nextDouble() * 8;
    _c.duration = Duration(
      milliseconds: ((_perchSecs + _flightSecs) * 1000).round(),
    );
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final v = _c.value; // 0..1 perch (long) -> flight -> land
          final pe = _perchEnd;
          // Flight-local progress 0..1 once she leaves the branch.
          final fv = v <= pe ? 0.0 : (v - pe) / (1 - pe);
          double dx = 0, dy = 0, rot = 0, flip = 1, flapPhase = 0;
          // Closed teardrop loop: she always travels head-first. Tangent
          // (sampled) gives pitch + bank; sprite mirrors smoothly when
          // the tangent points left, so she never slides backwards.
          Offset loopAt(double u) {
            final ph = u * math.pi * 2;
            final w = (widget.flying ? 58 : 32) * _loopW;
            final h = (widget.flying ? 30 : 19) * _loopH;
            return Offset(
              w * math.sin(ph) * (1 + 0.14 * math.cos(ph)),
              -h * (1 - math.cos(ph)) * (0.88 + 0.12 * math.sin(ph)),
            );
          }

          if (v < pe) {
            dy = -2 * math.sin(v / pe * math.pi * 3);
            rot = 0.015 * math.sin(v * 30);
          } else if (fv < 0.08) {
            final t = fv / 0.08;
            dy = 5 * Curves.easeIn.transform(t); // crouch, head forward
            rot = 0.08 * t;
            flapPhase = t * 1.2;
          } else if (fv < 0.78) {
            // Main flight: first 88% of the loop. Ease accel/decel,
            // derivative always > 0, head always leads the tangent.
            final t = (fv - 0.08) / 0.70;
            final u =
                0.88 * (t - 0.10 * math.sin(t * math.pi * 2) / (math.pi * 2));
            final pos = loopAt(u);
            final tan =
                loopAt((u + 0.004).clamp(0, 1)) -
                loopAt((u - 0.004).clamp(0, 1));
            dx = pos.dx;
            dy = pos.dy;
            // Mirror only, never squeeze: fractional scaleX stretched her
            // vertically (device screenshot). Head leads, body keeps shape.
            flip = tan.dx.isNegative ? -1.0 : 1.0;
            final pitch = math.atan2(tan.dy, tan.dx.abs());
            final bank = -0.08 * math.sin(u * math.pi * 2); // gentle lean
            rot = (pitch * 0.28 + bank).clamp(-0.18, 0.18);
            // Wingbeats synced to speed: fast takeoff, glide over the top.
            flapPhase = 9.5 * u + 1.2 * math.sin(u * math.pi * 2);
            dy +=
                2.2 * math.sin(flapPhase * math.pi * 2); // body bob/downstroke
          } else if (fv < 0.93) {
            // Landing approach: leave the loop early and glide/brake
            // into the branch. easeOutCubic = gradual deceleration;
            // body pitches up (chest forward, tail down) to brake,
            // wings beat slower but deeper, head stays forward (+x).
            final t = (fv - 0.78) / 0.15;
            final e = Curves.easeOutCubic.transform(t);
            final from = loopAt(0.88);
            // Slight arc: hover a touch above the branch before touch.
            dx = from.dx * (1 - e);
            dy = from.dy * (1 - e) - 7 * math.sin(e * math.pi) * (1 - e);
            flip = 1; // approaching head-first, facing travel
            // Pitch up to brake, easing back level near touchdown.
            rot = -0.22 * math.sin(math.min(1.0, t * 1.25) * math.pi * 0.72);
            // Braking flaps: fewer, deeper beats as speed drops.
            flapPhase = 8.36 + 2.2 * Curves.easeOut.transform(t);
            dy += 1.6 * (1 - t) * math.sin(flapPhase * math.pi * 2);
          } else {
            // Touchdown + settle: small balance sway and dip that
            // decays, wings fold (frame fades to perch), then still.
            final t = (fv - 0.93) / 0.07;
            final decay = math.exp(-3.2 * t);
            dy = 3.2 * decay * math.sin(t * math.pi * 2.2);
            dx = 1.4 * decay * math.sin(t * math.pi * 1.6);
            rot = 0.07 * decay * math.sin(t * math.pi * 2.6 + 0.6);
            flapPhase = 10.56 + 0.5 * t; // last slow fold beats
          }
          final airborne = v > pe && fv > 0.12 && fv < 0.93;
          return SizedBox(
            width: size * 1.9,
            height: size * 1.35,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                // Branch the dove perches on; fades as it leaves.
                Positioned(
                  bottom: size * 0.10,
                  child: Opacity(
                    opacity: airborne ? 0.35 : 0.9,
                    child: Container(
                      width: size * 0.95,
                      height: 4,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0x005C2440),
                            Color(0xFF5C2440),
                            Color(0xFFC4964A),
                            Color(0x00C4964A),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ),
                if (airborne)
                  CustomPaint(
                    size: Size(size * 1.9, size * 1.35),
                    painter: _FeatherPainter(fv, size),
                  ),
                Transform.translate(
                  offset: Offset(dx, dy),
                  child: Transform.rotate(
                    angle: rot,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(flip, 1, 1),
                      child: _doveFrame(fv, size, child, flapPhase),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        child: Image.asset(
          'assets/images/logo-transparent.png',
          height: size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

/// Real wing poses: perch logo, then generated frames wings-up / mid /
/// down / glide, cross-faded at flap rate so wings actually move.
Widget _doveFrame(
  double v,
  double size,
  Widget? perch, [
  double flapPhase = 0,
]) {
  if (v < 0.08 || v >= 1.0) return perch ?? const SizedBox.shrink();
  if (v >= 0.93) {
    // Settle: last braking beats cross-fade into the perched pose.
    final t = (v - 0.93) / 0.07;
    const seq = [1, 2, 3, 2];
    final f = seq[(flapPhase * seq.length).floor() % seq.length];
    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: 1 - t,
          child: Image.asset(
            'assets/images/dove-frame-$f.png',
            height: size,
            fit: BoxFit.contain,
          ),
        ),
        Opacity(opacity: t, child: perch ?? const SizedBox.shrink()),
      ],
    );
  }
  if (v >= 0.50 && v < 0.68) {
    // glide over top of loop
    return Image.asset(
      'assets/images/dove-frame-4.png',
      height: size,
      fit: BoxFit.contain,
    ); // glide
  }
  const seq = [1, 2, 3, 2]; // up -> mid -> down -> mid
  final pos = (flapPhase * seq.length) % seq.length; // synced to flight speed
  final i = pos.floor(), frac = pos - i;
  final a = seq[i], b = seq[(i + 1) % seq.length];
  return Stack(
    alignment: Alignment.center,
    children: [
      Image.asset(
        'assets/images/dove-frame-$a.png',
        height: size,
        fit: BoxFit.contain,
      ),
      Opacity(
        opacity: ((frac - 0.72) / 0.28).clamp(0.0, 1.0),
        child: Image.asset(
          'assets/images/dove-frame-$b.png',
          height: size,
          fit: BoxFit.contain,
        ),
      ),
    ],
  );
}

/// Small gold feather motes shed behind the dove during flight.
class _FeatherPainter extends CustomPainter {
  final double v;
  final double size;
  const _FeatherPainter(this.v, this.size);
  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint()..color = const Color(0xFFC4964A);
    for (var i = 0; i < 7; i++) {
      final t = (v * 1.6 + i / 7) % 1.0;
      final x = s.width * (0.72 - 0.45 * t) + 10 * math.sin(i * 2.3 + v * 9);
      final y = s.height * (0.30 + 0.45 * t);
      paint.color = const Color(0xFFC4964A).withValues(alpha: 0.55 * (1 - t));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 4 + i);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 7, height: 3),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FeatherPainter old) => old.v != v;
}

Widget sectionTitle(String t, {String? sub, VoidCallback? onMore}) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
  child: Row(
    children: [
      Container(
        width: 5,
        height: 30,
        decoration: BoxDecoration(
          gradient: goldGradient,
          borderRadius: BorderRadius.circular(99),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TrText(t, style: head(23, plum)),
            if (sub != null)
              TrText(sub, style: const TextStyle(color: muted, fontSize: 13)),
          ],
        ),
      ),
      if (onMore != null)
        TextButton(
          onPressed: onMore,
          child: const TrText(
            'شوفي الكل',
            style: TextStyle(color: terracotta, fontWeight: FontWeight.w800),
          ),
        ),
    ],
  ),
);

class ProductCard extends StatelessWidget {
  final Product p;
  final double width;
  const ProductCard(this.p, {super.key, this.width = 158});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final w = constraints.maxWidth.isFinite ? constraints.maxWidth : width;
      return Pressable(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ProductPage(product: p)),
        ),
        child: Container(
          width: w,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: line),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1AB06242),
                blurRadius: 16,
                offset: Offset(0, 7),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Hero(
                    tag: 'img-${p.id}',
                    child: productImage(p, height: w * 1.05, width: w),
                  ),
                  if (p.discountPct > 0)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          gradient: goldGradient,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: TrText(
                          '-${p.discountPct}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xE6B3261E),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: TrText(
                        'باقي ${3 + p.id.hashCode.abs() % 7} بس',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: AnimatedBuilder(
                      animation: store,
                      builder: (_, _) {
                        final fav = store.favourites.contains(p.id);
                        return Pressable(
                          onTap: () async {
                            await store.toggleFavourite(p);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: const BoxDecoration(
                              color: Color(0xE6FFFFFF),
                              shape: BoxShape.circle,
                            ),
                            child: AnimatedScale(
                              scale: fav ? 1.18 : 1,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.elasticOut,
                              child: Icon(
                                fav ? Icons.favorite : Icons.favorite_border,
                                size: 18,
                                color: terracotta,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrText(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, size: 16, color: gold),
                        TrText(
                          ' ${p.rating} ',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        Flexible(
                          child: TrText(
                            '(${p.reviews})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                        if (p.tag.isNotEmpty)
                          Expanded(
                            child: TrText(
                              p.tag,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                color: terracotta,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: TrText(
                            '${fmtSar(p.priceSar)} SAR',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: plum,
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                            ),
                          ),
                        ),
                        if (p.oldPriceSar != null) ...[
                          const SizedBox(width: 7),
                          TrText(
                            '${fmt(p.oldPriceSar!)}',
                            style: const TextStyle(
                              color: muted,
                              fontSize: 13,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget emptyState(IconData icon, String title, String sub) => Center(
  child: Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.7, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (_, t, child) => Transform.scale(scale: t, child: child),
          child: Container(
            padding: const EdgeInsets.all(26),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [soft, Color(0xFFF3DFD2)]),
              shape: BoxShape.circle,
            ),
            child: const AnimatedDove(size: 76),
          ),
        ),
        const SizedBox(height: 18),
        TrText(title, style: head(24, plum), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        TrText(
          sub,
          style: const TextStyle(color: muted, fontSize: 15),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  ),
);

class MembershipTier {
  final int index;
  final String name;
  final String benefit;
  final double progress;
  final String? nextName;
  final int pointsToNext;
  final int ordersToNext;
  const MembershipTier(
    this.index,
    this.name,
    this.benefit,
    this.progress,
    this.nextName,
    this.pointsToNext,
    this.ordersToNext,
  );
  bool get isTop => nextName == null;
}

String _dobIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _dobLabel(DateTime? d) =>
    d == null ? 'اختاري تاريخ ميلادك' : '${d.day}/${d.month}/${d.year}';

class Store extends ChangeNotifier {
  SharedPreferences? _p;
  String name = '', email = '', phone = '';
  DateTime? dateOfBirth;
  String address = '', city = '', district = '', street = '', landmark = '';
  double? lat, lng;
  Map<String, String> sizes = {'عباية': 'M', 'فستان': 'L', 'حذاء': '39'};
  bool loggedIn = false;
  int points = 0;
  int lifetimePoints = 0;
  List<Map<String, dynamic>> cart = [];
  List<Map<String, dynamic>> orders = [];
  List<String> favourites = [];
  List<Map<String, dynamic>> favouriteProducts = [];
  String? coupon;
  DateTime? gameCouponExpiresAt;
  String referralCode = '';
  String language = 'ar';
  String pendingReferralCode = '';
  List<String> usedCoupons = [];
  static const rate = 3519;
  static const servicePct = 0.08;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    name = _p!.getString('name') ?? '';
    email = _p!.getString('email') ?? '';
    phone = _p!.getString('phone') ?? '';
    dateOfBirth = DateTime.tryParse(_p!.getString('dateOfBirth') ?? '');
    address = _p!.getString('address') ?? '';
    lat = _p!.getDouble('lat');
    lng = _p!.getDouble('lng');
    city = _p!.getString('city') ?? '';
    district = _p!.getString('district') ?? '';
    street = _p!.getString('street') ?? '';
    landmark = _p!.getString('landmark') ?? '';
    final sz = _p!.getString('sizes');
    if (sz != null) sizes = (jsonDecode(sz) as Map).cast<String, String>();
    loggedIn = _p!.getBool('loggedIn') ?? false;
    points = _p!.getInt('points') ?? 0;
    lifetimePoints = _p!.getInt('lifetimePoints') ?? points;
    if (!(_p!.getBool('pointsSchemeV2') ?? false)) {
      // Fair conversion from old 100=5% to new 500=10% (x2.5, rounded up).
      points = PointsRules.migratedBalance(points);
      lifetimePoints = PointsRules.migratedBalance(lifetimePoints);
      await _p!.setBool('pointsSchemeV2', true);
    }
    cart = _decode(_p!.getString('cart'));
    orders = _decode(_p!.getString('orders'));
    favourites = _p!.getStringList('favourites') ?? [];
    favouriteProducts = _decode(_p!.getString('favouriteProducts'));
    referralCode = _p!.getString('referralCode') ?? '';
    language = _p!.getString('language') ?? 'ar';
    appLanguage.value = language;
    pendingReferralCode = _p!.getString('pendingReferralCode') ?? '';
    usedCoupons = _p!.getStringList('usedCoupons') ?? [];
    coupon = _p!.getString('appliedCoupon');
    gameCouponExpiresAt = DateTime.tryParse(_p!.getString('gameCouponExpiresAt') ?? '');
    if (coupon != null && coupon!.startsWith('GAME') &&
        (gameCouponExpiresAt == null || gameCouponExpiresAt!.isBefore(DateTime.now()))) {
      coupon = null; // 60-minute window passed: chance lost, next surprise is the second chance
      gameCouponExpiresAt = null;
    }
    if (coupon != null && CouponRules.cartError(coupon!, cartSar) != null) {
      coupon = null;
    }
    notifyListeners();
  }

  Future<void> setLanguage(String lang) async {
    language = lang == 'en' ? 'en' : 'ar';
    appLanguage.value = language;
    await save();
    notifyListeners();
  }

  List<Map<String, dynamic>> _decode(String? s) =>
      s == null ? [] : (jsonDecode(s) as List).cast<Map<String, dynamic>>();

  Future<void> save() async {
    await _p!.setString('name', name);
    await _p!.setString('email', email);
    await _p!.setString('phone', phone);
    if (dateOfBirth != null) {
      await _p!.setString('dateOfBirth', _dobIso(dateOfBirth!));
    } else {
      await _p!.remove('dateOfBirth');
    }
    await _p!.setString('address', address);
    if (lat != null) await _p!.setDouble('lat', lat!);
    if (lng != null) await _p!.setDouble('lng', lng!);
    await _p!.setString('city', city);
    await _p!.setString('district', district);
    await _p!.setString('street', street);
    await _p!.setString('landmark', landmark);
    await _p!.setString('sizes', jsonEncode(sizes));
    await _p!.setBool('loggedIn', loggedIn);
    await _p!.setInt('points', points);
    await _p!.setInt('lifetimePoints', lifetimePoints);
    await _p!.setString('cart', jsonEncode(cart));
    await _p!.setString('orders', jsonEncode(orders));
    await _p!.setStringList('favourites', favourites);
    await _p!.setString('favouriteProducts', jsonEncode(favouriteProducts));
    await _p!.setString('referralCode', referralCode);
    await _p!.setString('language', language);
    await _p!.setString('pendingReferralCode', pendingReferralCode);
    await _p!.setStringList('usedCoupons', usedCoupons);
    if (gameCouponExpiresAt == null) {
      await _p!.remove('gameCouponExpiresAt');
    } else {
      await _p!.setString('gameCouponExpiresAt', gameCouponExpiresAt!.toIso8601String());
    }
    if (coupon == null) {
      await _p!.remove('appliedCoupon');
    } else {
      await _p!.setString('appliedCoupon', coupon!);
    }
    notifyListeners();
  }

  double get cartSar =>
      cart.fold(0, (a, e) => a + (e['priceSar'] as num) * (e['qty'] as num));
  double get shipSar => cart.isEmpty || tierIndex >= 3
      ? 0
      : (coupon == 'FREE300' && cartSar >= 300 ? 0 : 24);
  double get serviceSar => cartSar * servicePct;
  static const couponPct = {
    'GMR15': 15,
    'BDAY20': 20,
    PointsRules.redeemCode: PointsRules.redeemPercent,
    'WHEEL5': 5,
    'WHEEL10': 10,
    'WHEEL15': 15,
    'WHEEL20': 20,
    'GAME5': 5,
    'GAME10': 10,
    'GAME15': 15,
    'GAME20': 20,
    'TIER5': 5,
    'TIER10': 10,
    'TIER15': 15,
    'TIER20': 20,
  };
  double get discountSar {
    if (coupon != null &&
        !CouponRules.isEligibleCode(coupon!, tierIndex: tierIndex)) {
      return 0;
    }
    // Birthday coupon gives no discount outside the actual birthday,
    // even if it was applied earlier and left in the cart.
    if (coupon != null &&
        !CouponRules.isEligibleCode(coupon!, tierIndex: tierIndex)) {
      coupon = null;
    }
    if (coupon != null && coupon!.startsWith('GAME') &&
        (gameCouponExpiresAt == null || gameCouponExpiresAt!.isBefore(DateTime.now()))) {
      return 0;
    }
    if (coupon != null && CouponRules.isBirthdayCode(coupon!)) {
      final win = CouponRules.birthdayWindow(dateOfBirth);
      if (!win.eligible || coupon != CouponRules.birthdayCode(win.year)) {
        return 0;
      }
    }
    return PointsRules.couponDiscountSar(
      coupon,
      cartSar,
      coupon == null ? 0 : CouponRules.percentForCode(coupon!),
    );
  }

  double get totalSar => cartSar + shipSar + serviceSar - discountSar;
  int get totalSdg => (totalSar * rate).round();

  /// A coupon whose conditions the cart no longer meets (e.g. FREE300
  /// after removing items below 300 SAR) is removed immediately, so it
  /// can never discount an order it does not qualify for.
  bool enforceCouponForCart() {
    if (coupon != null &&
        (CouponRules.cartError(coupon!, cartSar) != null ||
            usedCoupons.contains(coupon))) {
      coupon = null;
      return true;
    }
    return false;
  }

  bool get validPhone => RegExp(
    r'^\+(249\d{9}|966\d{9}|974\d{8}|971\d{9}|965\d{8}|968\d{8}|973\d{8})$',
  ).hasMatch(phone.replaceAll(RegExp(r'[\s-]'), ''));
  String get composedAddress => [
    city,
    district,
    street,
    if (landmark.isNotEmpty) 'أقرب علامة: $landmark',
  ].where((e) => e.trim().isNotEmpty).join('، ');
  List<String> get missingCheckout => [
    if (name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length < 2)
      'الاسم الأول والأخير',
    if (city.trim().isEmpty) 'المدينة',
    if (district.trim().isEmpty) 'الحي',
    if (street.trim().isEmpty) 'الشارع ورقم البيت',
    if (landmark.trim().isEmpty) 'أقرب علامة',
    if (!validPhone) 'رقم تلفون صحيح بمفتاح الدولة',
  ];
  // Membership: ONE calculation (store.tier) feeds header, card,
  // progress and benefits, so they can never contradict each other.
  // Tier is reached by confirmed orders only.
  static const tierNames = PointsRules.tierNames;
  static const tierOrders = PointsRules.tierOrders;

  /// Only payment-confirmed/completed orders count toward membership.
  int get qualifyingOrders => orders.where(PointsRules.isConfirmed).length;
  MembershipTier get tier {
    final idx = PointsRules.tierIndex(confirmedOrders: qualifyingOrders);
    final benefit = switch (idx) {
      0 => 'كوبون عضوية 5%، و100 نقطة لكل طلب مؤكد',
      1 => 'كوبون عضوية 10%، و100 نقطة لكل طلب مؤكد',
      2 => 'كوبون عضوية 15%، و100 نقطة لكل طلب مؤكد',
      _ => 'شحن مجاني دائماً، كوبون عضوية 20%، و100 نقطة لكل طلب مؤكد',
    };
    if (idx >= 3) {
      return MembershipTier(idx, tierNames[idx], benefit, 1, null, 0, 0);
    }
    final next = idx + 1;
    final progress = (qualifyingOrders / tierOrders[next]).clamp(0.0, 1.0);
    return MembershipTier(
      idx,
      tierNames[idx],
      benefit,
      progress,
      tierNames[next],
      0,
      (tierOrders[next] - qualifyingOrders).clamp(0, tierOrders[next]),
    );
  }

  int get tierIndex => tier.index;
  String get tierName => tier.name;
  double get tierProgress => tier.progress;
  String get tierBenefit => tier.benefit;

  Future<String?> claimTierCoupon() async {
    final code = PointsRules.tierCouponCodes[tierIndex];
    // Drip timing applies to membership coupons too: not stacked with
    // another active incentive, and after delay/inactivity.
    final existing = await fetchCoupons();
    final hasOtherActive = existing.any(
      (r) =>
          r['code'] != code && CouponRules.statusFor(r) == 'active',
    );
    if (hasOtherActive && !existing.any((r) => r['code'] == code)) {
      return 'عندك كوبون جاهز هسي، استعمليه أول وكوبون العضوية بيجي بعده';
    }
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid != null) {
        final existing = await client
            .from('coupons')
            .select()
            .eq('user_id', uid)
            .eq('code', code)
            .maybeSingle();
        if (existing != null && existing['used'] == true) {
          return 'كوبون عضويتك استُعمل من قبل';
        }
        if (existing == null) {
          await client.from('coupons').insert({
            'user_id': uid,
            'code': code,
            'title': 'عضوية $tierName',
            'percent': couponPct[code],
            'expires_at': DateTime.now()
                .add(const Duration(hours: 48))
                .toIso8601String(),
          });
        }
      }
    } catch (_) {}
    coupon = code;
    await save();
    return null;
  }

  /// Wheel probabilities: admin-controlled via app_config, safe defaults.
  Future<Map<String, int>> wheelWeights() async {
    const defaults = {
      'WHEEL5': 45,
      'WHEEL10': 30,
      'WHEEL15': 12,
      'WHEEL20': 3,
      'FREE300': 5,
      'NONE': 5,
    };
    try {
      final row = await Supabase.instance.client
          .from('app_config')
          .select()
          .eq('id', 1)
          .maybeSingle();
      final w = row?['wheel'];
      if (w is Map && w.isNotEmpty) {
        return w.map((k, v) => MapEntry('$k', (v as num).toInt()));
      }
    } catch (_) {}
    return defaults;
  }

  Future<String> spinWheel() async {
    final weights = await wheelWeights();
    final total = weights.values.fold(0, (a, b) => a + b);
    var roll = DateTime.now().microsecondsSinceEpoch % (total == 0 ? 1 : total);
    var result = 'NONE';
    for (final e in weights.entries) {
      if (roll < e.value) {
        result = e.key;
        break;
      }
      roll -= e.value;
    }
    if (result != 'NONE') {
      try {
        final client = Supabase.instance.client;
        final uid = client.auth.currentUser?.id;
        if (uid != null) {
          await client.from('coupons').insert({
            'user_id': uid,
            'code': result,
            'title': 'عجلة قُمرية — فزتي',
            'percent': couponPct[result] ?? 0,
            'expires_at': DateTime.now()
                .add(const Duration(hours: 48))
                .toIso8601String(),
          });
        }
      } catch (_) {}
      coupon = result;
      await save();
    }
    return result;
  }

  /// Logical-choice win: correct branch earns an escalating coupon
  /// (level from prefs streak), capped by admin odds, 60-minute window.
  Future<String> awardGameCoupon(int level) async {
    final weights = await wheelWeights();
    final pct = SurpriseGame.earnedPercent(
        level, weights, DateTime.now().microsecondsSinceEpoch);
    final code = SurpriseGame.codeForPercent(pct);
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid != null) {
        await client.from('coupons').insert({
          'user_id': uid,
          'code': code,
          'title': 'لعبة قُمرية — فزتي',
          'percent': pct,
          'expires_at': DateTime.now()
              .add(const Duration(minutes: SurpriseGame.orderWindowMinutes))
              .toIso8601String(),
        });
      }
    } catch (_) {}
    coupon = code;
    gameCouponExpiresAt = DateTime.now()
        .add(const Duration(minutes: SurpriseGame.orderWindowMinutes));
    await save();
    return code;
  }

  Future<void> toggleFavourite(Product p) async {
    if (favourites.contains(p.id)) {
      favourites.remove(p.id);
      favouriteProducts.removeWhere((e) => e['id'] == p.id);
    } else {
      favourites.add(p.id);
      favouriteProducts.removeWhere((e) => e['id'] == p.id);
      favouriteProducts.add({
        'id': p.id, 'name': p.name, 'desc': p.desc, 'image': p.image,
        'images': p.images, 'priceSar': p.priceSar, 'oldPriceSar': p.oldPriceSar,
        'sizes': p.sizes, 'colors': p.colors, 'colorOptions': p.colorOptions,
        'category': p.category, 'goodsId': p.goodsId, 'url': p.sheinUrl,
      });
    }
    await save();
  }

  void addToCart(
    Product p,
    String size, {
    String color = '',
    String colorImage = '',
  }) {
    final i = cart.indexWhere(
      (e) =>
          e['id'] == p.id && e['size'] == size && (e['color'] ?? '') == color,
    );
    if (i >= 0) {
      cart[i]['qty'] = (cart[i]['qty'] as int) + 1;
    } else {
      cart.add({
        'id': p.id,
        'url': p.sheinUrl,
        'goods_id': p.goodsId.isNotEmpty
            ? p.goodsId
            : p.id.startsWith('shein-')
            ? p.id.substring(6)
            : '',
        'name': p.name,
        'image': p.image,
        'images': p.images,
        'priceSar': p.priceSar,
        'size': size,
        'color': color,
        'colorImage': colorImage,
        'qty': 1,
      });
    }
    enforceCouponForCart();
    save();
  }

  Future<void> syncProfile() async {
    await save();
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      final base = {
        'id': uid,
        'full_name': name,
        'email': email,
        'phone': phone,
        'points': points,
        'lifetime_points': lifetimePoints,
      };
      final withDob = {
        ...base,
        if (dateOfBirth != null) 'date_of_birth': _dobIso(dateOfBirth!),
      };
      try {
        await client.from('profiles').upsert({
          ...withDob,
          'address': composedAddress,
          'city': city,
          'sizes': sizes,
        });
      } catch (_) {
        try {
          await client.from('profiles').upsert(withDob);
        } catch (_) {
          // date_of_birth column not migrated yet: keep profile syncing.
          await client.from('profiles').upsert(base);
        }
      }
    } catch (_) {}
  }

  bool syncingOrders = false;
  Future<void> syncOrders() async {
    if (syncingOrders) return;
    syncingOrders = true;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      for (final o in orders.where(
        (o) => o['remoteId'] == null || o['syncPending'] == true,
      )) {
        await pushOrder(o);
      }
      final rows = await client
          .from('orders')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false);
      final remote = <Map<String, dynamic>>[];
      for (final r in (rows as List)) {
        final m = (r as Map).cast<String, dynamic>();
        remote.add({
          'remoteId': m['id'],
          'no': m['order_no'] ?? m['id'],
          'items': m['items'] is String
              ? m['items']
              : orderItemsSummary({'itemsData': m['items']}),
          'totalSdg': m['total_sdg'] ?? 0,
          'status': m['status'] ?? 'بانتظار تأكيد الدفع',
          'paymentStatus': m['payment_status'] ?? 'pending',
          'stage': m['stage'] ?? 0,
          'history': m['status_history'] ?? [],
          'date': m['created_at'],
          'itemsData': m['items'] is List ? m['items'] : null,
          'coupon': m['coupon_code'],
        });
      }
      if (remote.isNotEmpty) {
        // Preserve local points bookkeeping across the remote refresh.
        for (final r in remote) {
          final local = orders
              .where(
                (o) =>
                    '${o['remoteId']}' == '${r['remoteId']}' ||
                    '${o['no']}' == '${r['no']}',
              )
              .firstOrNull;
          if (local != null) {
            for (final k in [
              'productsSar',
              'pointsEarned',
              'pointsAwarded',
              'pointsReversed',
              'itemsData',
            ]) {
              if (local[k] != null) r[k] = local[k];
            }
          }
          r['productsSar'] ??= PointsRules.productsSarOf(r);
        }
        final remoteKeys = remote
            .map((e) => '${e['remoteId']}|${e['no']}')
            .toSet();
        final localOnly = orders
            .where(
              (o) =>
                  o['remoteId'] == null &&
                  !remoteKeys.contains('${o['remoteId']}|${o['no']}') &&
                  !remote.any(
                    (r) =>
                        r['totalSdg'] == o['totalSdg'] &&
                        r['items'] == o['items'],
                  ),
            )
            .toList();
        orders = [...remote, ...localOnly];
        await save();
      }
      await reconcilePoints();
      await rewardReferralIfEligible();
    } catch (_) {
    } finally {
      syncingOrders = false;
      notifyListeners();
    }
  }

  // Welcome/shipping coupons are seeded once. The birthday coupon is
  // NEVER seeded: it is granted only inside the real birthday window of
  // the customer's registered date of birth (see CouponRules).
  static const couponDefs = {
    'GMR15': ('أهلاً بيك', 15),
    'FREE300': ('شحن علينا', 0),
    PointsRules.redeemCode: ('نقاطك', PointsRules.redeemPercent),
  };

  /// Seed welcome coupons once, grant/clean the birthday coupon by DOB,
  /// and return the customer's real coupon rows.
  Future<List<Map<String, dynamic>>> fetchCoupons() async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return [];
      var rows =
          ((await client.from('coupons').select().eq('user_id', uid)) as List)
              .cast<Map<String, dynamic>>();
      var changed = false;
      // Drip: one incentive at a time, after delay/inactivity (admin
      // rules in app_config.coupon_drip), with a short expiry.
      var drip = const CouponDrip();
      try {
        final cfg = await client
            .from('app_config')
            .select()
            .eq('id', 1)
            .maybeSingle();
        drip = CouponDrip.fromJson(cfg?['coupon_drip']);
      } catch (_) {}
      final createdAt = DateTime.tryParse(
        client.auth.currentUser?.createdAt ?? '',
      );
      final ageDays = createdAt == null
          ? 999
          : DateTime.now().difference(createdAt).inDays;
      final lastOrder = orders
          .map((o) => DateTime.tryParse('${o['date'] ?? ''}'))
          .whereType<DateTime>()
          .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
      final sinceOrder = lastOrder == null
          ? ageDays
          : DateTime.now().difference(lastOrder).inDays;
      bool hasActiveIncentive() => rows.any(
        (r) =>
            CouponRules.statusFor(r) == 'active' &&
            CouponRules.isEligible(r, tierIndex: tierIndex),
      );
      for (final code in ['GMR15', 'FREE300']) {
        if (rows.any((r) => r['code'] == code)) continue;
        if (!drip.due(
          code,
          accountAgeDays: ageDays,
          daysSinceLastOrder: sinceOrder,
          hasActiveIncentive: hasActiveIncentive(),
        )) {
          continue;
        }
        await client.from('coupons').insert({
          'user_id': uid,
          'code': code,
          'title': couponDefs[code]!.$1,
          'percent': couponDefs[code]!.$2,
          'expires_at': DateTime.now()
              .add(Duration(hours: drip.expiryHours))
              .toIso8601String(),
        });
        changed = true;
        break; // one at a time
      }
      // Birthday: remove the old generic BDAY20 that was seeded without a
      // date of birth, and grant the yearly coupon only in-window.
      final win = CouponRules.birthdayWindow(dateOfBirth);
      if (rows.any((r) => r['code'] == 'BDAY20')) {
        await client
            .from('coupons')
            .delete()
            .eq('user_id', uid)
            .eq('code', 'BDAY20');
        changed = true;
      }
      if (win.eligible) {
        final code = CouponRules.birthdayCode(win.year);
        if (!rows.any((r) => r['code'] == code)) {
          await client.from('coupons').insert({
            'user_id': uid,
            'code': code,
            'title': 'عيد ميلادك',
            'percent': CouponRules.birthdayPercent,
            'expires_at': win.expiresAt!.toIso8601String(),
          });
          changed = true;
        }
      }
      if (changed) {
        rows =
            ((await client.from('coupons').select().eq('user_id', uid)) as List)
                .cast<Map<String, dynamic>>();
      }
      // Hide any birthday row that is not this year's in-window grant.
      rows = rows.where((r) {
        final code = '${r['code']}';
        if (!CouponRules.isBirthdayCode(code)) return true;
        return win.eligible && code == CouponRules.birthdayCode(win.year);
      }).toList();
      // Remove/hide unearned seeded tier & wheel coupons.
      final unearned = rows
          .where((r) => !CouponRules.isEligible(r, tierIndex: tierIndex))
          .toList();
      for (final r in unearned) {
        try {
          await client.from('coupons').delete().eq('id', r['id']);
        } catch (_) {}
      }
      rows = rows
          .where((r) => CouponRules.isEligible(r, tierIndex: tierIndex))
          .toList();
      // Pull back absurd stored expiries (711/1441h on device) to the
      // hour-based cap, in the DB and in what she sees.
      for (final r in rows) {
        if (CouponRules.isBirthdayCode('${r['code']}')) continue;
        if (CouponRules.statusFor(r) != 'active') continue;
        final exp = DateTime.tryParse('${r['expires_at'] ?? ''}');
        if (exp == null) continue;
        final capped = CouponRules.cappedExpiry(exp);
        if (capped.isBefore(exp)) {
          r['expires_at'] = capped.toUtc().toIso8601String();
          try {
            await client
                .from('coupons')
                .update({'expires_at': r['expires_at']})
                .eq('id', r['id']);
          } catch (_) {}
        }
        if (usedCoupons.contains('${r['code']}')) r['used'] = true;
      }
      rows = CouponRules.dedupe(rows);
      rows.sort((a, b) {
        int rank(Map<String, dynamic> r) => switch (CouponRules.statusFor(r)) {
          'active' => 0,
          'used' => 1,
          _ => 2,
        };
        final byStatus = rank(a).compareTo(rank(b));
        if (byStatus != 0) return byStatus;
        return '${a['expires_at'] ?? ''}'.compareTo('${b['expires_at'] ?? ''}');
      });
      return rows;
    } catch (_) {
      return [];
    }
  }

  /// One coupon per order: auto-apply the best eligible one.
  Future<void> applyBestCoupon() async {
    if (cart.isEmpty) return;
    final rows = await fetchCoupons();
    String? best; var bestVal = -1.0;
    for (final r in rows) {
      if (CouponRules.statusFor(r) != 'active') continue;
      final code = '${r['code']}';
      if (CouponRules.cartError(code, cartSar) != null) continue;
      if (!CouponRules.isEligible(r, tierIndex: tierIndex)) continue;
      final val = code == 'FREE300' ? shipSar : PointsRules.couponDiscountSar(code, cartSar, CouponRules.percentForCode(code));
      if (val > bestVal) { bestVal = val; best = code; }
    }
    if (best != null && coupon != best) { coupon = best; await save(); }
  }

  /// Validate against DB: exists for this customer, unused, unexpired.
  /// Birthday codes additionally require a registered DOB in-window.
  Future<String?> validateCoupon(String code) async {
    if (!CouponRules.isKnownCode(code)) return 'هذا الكوبون غير صالح';
    if (usedCoupons.contains(code)) return 'هذا الكوبون استُعمل من قبل';
    final cartErr = CouponRules.cartError(code, cartSar);
    if (cartErr != null) return cartErr;
    if (!CouponRules.isEligibleCode(code, tierIndex: tierIndex)) {
      return 'هذا الكوبون ما متاح لعضويتك الحالية';
    }
    if (CouponRules.isBirthdayCode(code)) {
      final win = CouponRules.birthdayWindow(dateOfBirth);
      if (dateOfBirth == null) {
        return 'أضيفي تاريخ ميلادك في بياناتي عشان كوبون عيد الميلاد';
      }
      if (!win.eligible || code != CouponRules.birthdayCode(win.year)) {
        return 'كوبون عيد الميلاد بيظهر يوم عيد ميلادك بس';
      }
    }
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return null; // guest test flow: local only
      await fetchCoupons();
      final rows = await client
          .from('coupons')
          .select()
          .eq('user_id', uid)
          .eq('code', code);
      if ((rows as List).isEmpty) return 'هذا الكوبون غير موجود في حسابك';
      final all = (rows as List)
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
      final usable = all.where(
        (r) =>
            CouponRules.isEligible(r, tierIndex: tierIndex) &&
            CouponRules.statusFor(r) == 'active',
      );
      if (usable.isNotEmpty) return null;
      if (all.any((r) => r['used'] == true)) {
        return 'هذا الكوبون استُعمل من قبل';
      }
      if (all.any((r) => CouponRules.statusFor(r) == 'expired')) {
        return 'هذا الكوبون انتهت صلاحيته';
      }
      return 'هذا الكوبون غير متاح في حسابك';
    } catch (_) {
      return null; // offline: don't block, consumption retries at order
    }
  }

  /// Single-use, enforced locally the moment an order is placed (even
  /// offline) and in the DB on sync. A consumed coupon can never be
  /// applied again.
  Future<void> _consumeCoupon(String? code) async {
    if (code == null) return;
    if (!usedCoupons.contains(code)) usedCoupons.add(code);
    if (coupon == code) coupon = null;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      await client
          .from('coupons')
          .update({'used': true})
          .eq('user_id', uid)
          .eq('code', code)
          .eq('used', false);
    } catch (_) {}
  }

  /// Record a points movement in profile + ledger.
  Future<void> _recordPoints(int delta, String reason) async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      try {
        await client
            .from('profiles')
            .update({'points': points, 'lifetime_points': lifetimePoints})
            .eq('id', uid);
      } catch (_) {
        await client.from('profiles').update({'points': points}).eq('id', uid);
      }
      await client.from('points_ledger').insert({
        'user_id': uid,
        'delta': delta,
        'reason': reason,
        'balance': points,
      });
    } catch (_) {}
  }

  /// Registration benefit is the bronze 5% membership coupon, not
  /// free points: points are earned only from confirmed orders.
  Future<void> grantWelcomePointsOnce() async {}

  /// Redeem 500 points -> PTS10: 10% off products, capped at 50 SAR.
  Future<String?> redeemPoints() async {
    if (points < PointsRules.redeemPoints) {
      return 'نقاطك أقل من 500، كمّلي طلباتك وارجعي';
    }
    points -= PointsRules.redeemPoints;
    await save();
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid != null) {
        await client.from('coupons').insert({
          'user_id': uid,
          'code': PointsRules.redeemCode,
          'title': 'نقاطك: خصم 10% حتى 50 SAR',
          'percent': PointsRules.redeemPercent,
          'expires_at': DateTime.now()
              .add(const Duration(hours: CouponRules.maxExpiryHours))
              .toIso8601String(),
        });
      }
    } catch (_) {}
    await _recordPoints(
      -PointsRules.redeemPoints,
      'استبدال 500 نقطة بكوبون PTS10 (خصم 10% حتى 50 SAR)',
    );
    notifyListeners();
    return null;
  }

  /// Award points after payment confirmation; deduct on cancel/refund.
  /// Idempotent per order via local flags + ledger reason check, so the
  /// admin award and the app sync can never double-credit.
  Future<void> reconcilePoints() async {
    var changed = false;
    for (final o in orders) {
      final no = o['no'];
      if (PointsRules.isConfirmed(o) && o['pointsAwarded'] != true) {
        final earned = PointsRules.earnedForConfirmedOrder();
        o['pointsEarned'] = earned;
        o['pointsAwarded'] = true;
        o['pointsReversed'] = false;
        changed = true;
        var alreadyInLedger = false;
        try {
          final client = Supabase.instance.client;
          final uid = client.auth.currentUser?.id;
          if (uid != null) {
            final row = await client
                .from('points_ledger')
                .select()
                .eq('user_id', uid)
                .eq('reason', 'طلب رقم $no')
                .maybeSingle();
            alreadyInLedger = row != null;
            if (alreadyInLedger) {
              final prof = await client
                  .from('profiles')
                  .select()
                  .eq('id', uid)
                  .maybeSingle();
              if (prof != null) {
                points = (prof['points'] as num?)?.toInt() ?? points;
                lifetimePoints =
                    (prof['lifetime_points'] as num?)?.toInt() ??
                    lifetimePoints;
              }
            }
          }
        } catch (_) {}
        if (!alreadyInLedger && earned > 0) {
          points += earned;
          lifetimePoints += earned;
          await _recordPoints(earned, 'طلب رقم $no');
        }
      } else if (PointsRules.isCancelled(o) &&
          o['pointsAwarded'] == true &&
          o['pointsReversed'] != true) {
        final earned = (o['pointsEarned'] as num?)?.toInt() ?? 0;
        o['pointsReversed'] = true;
        o['pointsAwarded'] = false;
        changed = true;
        if (earned > 0) {
          final deducted = earned > points ? points : earned;
          points -= deducted;
          lifetimePoints = lifetimePoints > earned
              ? lifetimePoints - earned
              : 0;
          await _recordPoints(-deducted, 'خصم نقاط طلب ملغي/مسترد رقم $no');
        }
      }
    }
    if (changed) await save();
  }

  /// Push one local order (+ Bankak notice) to Supabase. True only when
  /// the remote row exists (what admin reads). Failures recorded on the
  /// order and retried by syncOrders, never swallowed.
  Future<bool> pushOrder(Map<String, dynamic> order) async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) {
        order['syncPending'] = true;
        order['syncError'] = 'no_session';
        return false;
      }
      if (order['notice'] != null && order['noticeUrl'] == null) {
        try {
          final noticePath = '${order['notice']}';
          var ext = noticePath.split('.').last.toLowerCase();
          if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) ext = 'jpg';
          final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
          await client.storage
              .from('bankak-notices')
              .upload(path, File(noticePath),
                  fileOptions: FileOptions(
                      contentType: ext == 'png'
                          ? 'image/png'
                          : ext == 'webp'
                              ? 'image/webp'
                              : 'image/jpeg'))
              .timeout(const Duration(seconds: 60));
          order['noticeUrl'] = path;
          order['noticeUploadFailed'] = false;
        } catch (e) {
          order['noticeUploadFailed'] = true;
          order['syncError'] = 'notice_upload:$e';
          debugPrint('[gomriya-order] notice upload failed: $e');
        }
      }
      if (order['remoteId'] != null) {
        if (order['noticeUrl'] != null && order['noticeAttached'] != true) {
          await client.from('orders').update(
              {'bankak_notice_url': order['noticeUrl']}).eq('id', order['remoteId']);
          order['noticeAttached'] = true;
        }
        await _consumeCoupon(order['coupon'] as String?);
        order['syncPending'] = order['noticeUploadFailed'] == true;
        return true;
      }
      final ocr = (order['ocr'] as Map?)?.cast<String, dynamic>();
      final payload = <String, dynamic>{
        'user_id': uid,
        'customer_name': name,
        'customer_phone': order['phone'] ?? phone,
        'customer_email': email,
        'delivery_address':
            '${order['deliveryAddress'] ?? composedAddress}${order['lat'] != null ? ' | الإحداثيات: ${order['lat']},${order['lng']} (https://maps.google.com/?q=${order['lat']},${order['lng']})' : ''}',
        'items': order['itemsData'],
        'total_sdg': order['totalSdg'],
        'coupon_code': order['coupon'],
        'status': order['status'],
        'payment_status': 'pending',
        'bankak_notice_url': order['noticeUrl'],
        if (ocr != null) ...{
          'bankak_amount': ocr['bankak_amount'],
          'bankak_trx_id': ocr['bankak_trx_id'],
          'bankak_date': ocr['bankak_date'],
          'bankak_to_account': ocr['bankak_to_account'],
          'bankak_to_name': ocr['bankak_to_name'],
        },
      };
      final stripSets = <List<String>>[
        [],
        ['bankak_amount','bankak_trx_id','bankak_date','bankak_to_account','bankak_to_name'],
        ['delivery_address'],
        ['customer_name','customer_phone','customer_email','payment_status'],
      ];
      Object? lastError;
      for (final strip in stripSets) {
        final attempt = Map<String, dynamic>.from(payload)
          ..removeWhere((k, _) => strip.contains(k));
        try {
          final inserted = await client.from('orders').insert(attempt)
              .select().single().timeout(const Duration(seconds: 30));
          order['remoteId'] = inserted['id'];
          if (inserted['order_no'] != null) order['no'] = inserted['order_no'];
          order['paymentStatus'] = 'pending';
          order['noticeAttached'] = order['noticeUrl'] != null;
          order['syncPending'] = order['noticeUploadFailed'] == true;
          if (order['syncPending'] != true) order['syncError'] = null;
          await _consumeCoupon(order['coupon'] as String?);
          await save();
          debugPrint('[gomriya-order] remote ${order['no']} notice=${order['noticeUrl']}');
          return true;
        } catch (e) {
          lastError = e;
          debugPrint('[gomriya-order] insert strip=$strip failed: $e');
        }
      }
      order['syncPending'] = true;
      order['syncError'] = 'insert:$lastError';
      await save();
      return false;
    } catch (e) {
      order['syncPending'] = true;
      order['syncError'] = '$e';
      debugPrint('[gomriya-order] push failed: $e');
      return false;
    }
  }



  // ---- Referral invite -------------------------------------------------
  // One code per customer (server-generated, unique). Invitee claims it
  // once and receives REF10; the referrer earns 100 points (counting
  // toward lifetime/membership) only after the invitee's first
  // payment-confirmed order. All enforcement is server-side in the
  // claim_referral / reward_referral_for_order RPCs (schema-additions).
  Future<String> ensureReferralCode() async {
    if (referralCode.isNotEmpty) return referralCode;
    try {
      final res = await Supabase.instance.client.rpc(
        'ensure_referral_code',
      );
      final code = '${res ?? ''}'.trim();
      if (ReferralRules.isValidCode(code)) {
        referralCode = ReferralRules.normalizeCode(code);
        await save();
      }
    } catch (_) {}
    return referralCode;
  }

  Future<String?> claimReferral(String rawCode) async {
    final code = ReferralRules.normalizeCode(rawCode);
    if (!ReferralRules.isValidCode(code)) {
      return 'كود الدعوة ما صحيح، تأكدي منه وحاولي مرة أخرى';
    }
    if (code == referralCode) return 'ما بتقدري تستعملي كود دعوتك بنفسك';
    try {
      final res = await Supabase.instance.client.rpc(
        'claim_referral',
        params: {'p_code': code},
      );
      final status = '${(res as Map?)?['status'] ?? ''}';
      if (status == 'claimed' || status == 'already_claimed') {
        pendingReferralCode = '';
        await save();
        return status == 'claimed'
            ? 'وصلتك هدية الدعوة: كوبون REF10 خصم 10% في كوبوناتك'
            : 'كود الدعوة مسجل في حسابك من قبل';
      }
      return switch (status) {
        'self' => 'ما بتقدري تستعملي كود دعوتك بنفسك',
        'not_found' => 'كود الدعوة ما موجود، تأكدي منه',
        'already_ordered' => 'الدعوة للزبونات الجدد قبل أول طلب',
        'duplicate' => 'الحساب ده مسجل بدعوة من قبل',
        _ => 'ما قدرنا نسجل الدعوة هسي، حاولي بعد قليل',
      };
    } catch (_) {
      // Offline / SQL not deployed yet: keep it pending, retry on login.
      pendingReferralCode = code;
      await save();
      return 'حنسجل كود الدعوة أول ما يتوفر الاتصال';
    }
  }

  Future<({int invited, int rewarded, int points})> referralStats() async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return (invited: 0, rewarded: 0, points: 0);
      final rows = await client
          .from('referrals')
          .select()
          .eq('referrer_id', uid);
      final list = (rows as List).whereType<Map>().toList();
      final rewarded = list.where((r) => r['status'] == 'rewarded').length;
      return (
        invited: list.length,
        rewarded: rewarded,
        points: rewarded * ReferralRules.referrerPoints,
      );
    } catch (_) {
      return (invited: 0, rewarded: 0, points: 0);
    }
  }

  /// After sync, if this customer was invited and her first order is
  /// payment-confirmed, ask the server to reward her referrer once.
  Future<void> rewardReferralIfEligible() async {
    final confirmed = orders.where(PointsRules.isConfirmed).toList();
    if (confirmed.isEmpty) return;
    final first = confirmed.last;
    final remoteId = first['remoteId'];
    if (remoteId == null || first['referralRewardChecked'] == true) return;
    try {
      await Supabase.instance.client.rpc(
        'reward_referral_for_order',
        params: {'p_order_id': remoteId},
      );
      first['referralRewardChecked'] = true;
      await save();
    } catch (_) {}
  }

  Future<Map<String, dynamic>> placeOrder(
    String? noticePath, [
    Map<String, dynamic>? ocr,
  ]) async {
    // Final cart validation: a birthday coupon left in the cart gives no
    if (coupon != null &&
        !CouponRules.isEligibleCode(coupon!, tierIndex: tierIndex)) {
      coupon = null;
    }
    if (coupon != null && CouponRules.isBirthdayCode(coupon!)) {
      final win = CouponRules.birthdayWindow(dateOfBirth);
      if (!win.eligible || coupon != CouponRules.birthdayCode(win.year)) {
        coupon = null;
      }
    }
    // Minimum-spend / already-used coupons never reach an order.
    enforceCouponForCart();
    final order = <String, dynamic>{
      'no': 1043 + orders.length,
      'items': cart
          .map(
            (e) =>
                '${e['name']}، مقاس ${e['size']}${'${e['color'] ?? ''}'.isNotEmpty ? '، اللون ${e['color']}' : ''}، العدد ${e['qty']}${'${e['url'] ?? ''}'.isNotEmpty ? '، رابط شي إن: ${e['url']}' : ''}',
          )
          .join(' و'),
      'totalSdg': totalSdg,
      'itemsData': cart.map((e) => Map<String, dynamic>.from(e)).toList(),
      'status': 'بانتظار تأكيد الدفع',
      'stage': 0,
      'notice': noticePath,
      'date': DateTime.now().toIso8601String(),
      'deliveryAddress': composedAddress,
      'phone': phone,
      'lat': lat,
      'lng': lng,
    };
    orders.insert(0, order);
    final usedCoupon = coupon;
    // No points yet: they are added only after payment confirmation.
    order['productsSar'] = cartSar;
    order['pointsPending'] = PointsRules.earnedForConfirmedOrder();
    order['coupon'] = usedCoupon;
    cart = [];
    coupon = null;
    await _consumeCoupon(usedCoupon);
    order['ocr'] = ocr;
    order['syncPending'] = true;
    await save();
    await pushOrder(order);
    await save();
    return order;
  }
}

final store = Store();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Never let a stray async/framework error take the app down.
  FlutterError.onError = (d) => FlutterError.presentError(d);
  // Never show Flutter's grey error screen: any widget build failure
  // becomes a calm in-page card and the rest of the app keeps working.
  ErrorWidget.builder = (details) => Material(
    color: cream,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline_rounded, color: plum, size: 40),
            const SizedBox(height: 12),
            TrText(
              'حصلت مشكلة صغيرة في العرض',
              style: head(20, plum),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            const TrText(
              'ارجعي خطوة وحاولي مرة أخرى، بياناتك محفوظة.',
              style: TextStyle(color: muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
  ui.PlatformDispatcher.instance.onError = (e, st) => true;
  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
  } catch (_) {}
  await store.load();
  var splashIndex = 0;
  try {
    splashIndex = await selectAndPersistSplashIndex();
  } catch (_) {
    // A preferences failure must never block launch. The next successful
    // launch will resume persisted no-repeat rotation.
    splashIndex = chooseSplashIndex(imageCount: splashImages.length);
  }
  runApp(GomriyaApp(splashIndex: splashIndex));
}

class GomriyaApp extends StatelessWidget {
  const GomriyaApp({super.key, this.splashIndex = 0});

  final int splashIndex;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLanguage,
      builder: (_, lang, _) => MaterialApp(
      title: 'Gomriya',
      debugShowCheckedModeBanner: false,
      locale: Locale(lang),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: lang == 'en' ? 'Jakarta' : 'Cairo',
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
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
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
            textStyle: TextStyle(
              fontFamily: lang == 'en' ? 'Jakarta' : 'Cairo',
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      home: SplashPage(splashIndex: splashIndex),
      ),
    );
  }
}

TextStyle head(double s, [Color c = ink]) => TextStyle(
  fontFamily: isEnglish ? 'Jakarta' : 'Cairo',
  fontSize: s,
  fontWeight: FontWeight.w700,
  color: c,
);

/// Small × inside an input to clear everything typed, one tap.
Widget? clearSuffix(TextEditingController c) => ValueListenableBuilder<TextEditingValue>(
  valueListenable: c,
  builder: (_, v, _) => v.text.isEmpty
      ? const SizedBox.shrink()
      : IconButton(
          icon: const Icon(Icons.close_rounded, color: muted, size: 20),
          tooltip: tr('مسح'),
          onPressed: c.clear,
        ),
);

/// Physical back arrow: RTL back points right, LTR back points left.
/// (arrow icons auto-flip in RTL, which reversed it before.)
Widget backArrowIcon({Color color = plum, double size = 22}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Icon(
    isEnglish ? Icons.arrow_back_ios_new_rounded : Icons.arrow_forward_ios_rounded,
    color: color, size: size,
  ),
);

/// Added-to-cart toast with a clear tappable "الذهاب إلى السلة" button.
void snackCart(BuildContext c, String m) {
  final nav = Navigator.of(c);
  ScaffoldMessenger.of(c).showSnackBar(
    SnackBar(
      content: TrText(m, style: const TextStyle(fontWeight: FontWeight.w700)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: plum,
      duration: const Duration(seconds: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: const EdgeInsets.all(18),
      action: SnackBarAction(
        label: tr('الذهاب إلى السلة'),
        textColor: const Color(0xFFFFE1BE),
        onPressed: () => nav.push(
          MaterialPageRoute(builder: (_) => const CartPage()),
        ),
      ),
    ),
  );
}

void snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(
  SnackBar(
    content: TrText(m, style: const TextStyle(fontWeight: FontWeight.w700)),
    behavior: SnackBarBehavior.floating,
    backgroundColor: plum,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    margin: const EdgeInsets.all(18),
  ),
);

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
  const SplashPage({super.key, this.splashIndex = 0});

  final int splashIndex;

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
              splashImages[widget.splashIndex % splashImages.length],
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
          // Floating gold sparkles
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Stack(
              children: [
                for (var i = 0; i < 14; i++)
                  Positioned(
                    right: 24.0 + (i * 53) % 320,
                    top: 90.0 + ((i * 97) % 460) - _c.value * 46,
                    child: Opacity(
                      opacity:
                          (0.25 + 0.55 * ((i % 3) / 2)) * (1 - _c.value * 0.35),
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        size: 12.0 + (i % 4) * 5,
                        color: const Color(0xFFE3B86B),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              child: Column(
                children: [
                  _rise(
                    _seg(0.02, 0.30),
                    const AnimatedDove(size: 118, flying: true),
                  ),
                  _rise(
                    _seg(0.10, 0.44),
                    Container(
                      padding: const EdgeInsets.fromLTRB(30, 2, 30, 12),
                      decoration: BoxDecoration(
                        color: cream.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: plum.withValues(alpha: 0.18),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TrText(
                            'قُمرية',
                            style: head(54, plum).copyWith(
                              shadows: const [
                                Shadow(
                                  color: Colors.white,
                                  blurRadius: 12,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                          const TrText(
                            'GOMRIYA',
                            style: TextStyle(
                              color: plum,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 7,
                              shadows: [
                                Shadow(
                                  color: Colors.white,
                                  blurRadius: 10,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  _rise(
                    _seg(0.34, 0.60),
                    TrText(
                      'قطعتك البتحبيها، تصلك لحد عندك',
                      style: head(27, plum),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _rise(
                    _seg(0.42, 0.66),
                    const TrText(
                      'اختاري من شي إن، وخلّي الباقي علينا',
                      style: TextStyle(color: muted, fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _rise(
                    _seg(0.50, 0.78),
                    GradientButton(
                      'ابدئي التسوق',
                      icon: Icons.shopping_bag_rounded,
                      onTap: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              (store.loggedIn &&
                                  Supabase
                                          .instance
                                          .client
                                          .auth
                                          .currentUser
                                          ?.emailConfirmedAt !=
                                      null)
                              ? const Shell()
                              : const AuthPage(),
                        ),
                      ),
                    ),
                    dy: 34,
                  ),
                  const SizedBox(height: 18),
                  _rise(
                    _seg(0.58, 0.84),
                    const SizedBox(
                      width: 130,
                      child: Shimmer(height: 7, radius: 99),
                    ),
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
  DateTime? dob;
  String dialCode = '+249';
  static const dialCodes = [
    ('+249', 'السودان'),
    ('+966', 'السعودية'),
    ('+974', 'قطر'),
    ('+971', 'الإمارات'),
    ('+965', 'الكويت'),
    ('+968', 'عُمان'),
    ('+973', 'البحرين'),
  ];
  String get fullPhone =>
      dialCode +
      phoneC.text
          .replaceAll(RegExp(r'[^0-9]'), '')
          .replaceFirst(RegExp(r'^0+'), '');
  final nameC = TextEditingController(),
      emailC = TextEditingController(),
      phoneC = TextEditingController(),
      referralC = TextEditingController(),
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

  Future<void> pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: dob ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year - 13, now.month, now.day),
      helpText: 'تاريخ ميلادك',
      cancelText: 'إلغاء',
      confirmText: 'اختيار',
    );
    if (picked != null && mounted) setState(() => dob = picked);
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
          data: {
            'full_name': _normalizeName(nameC.text),
            'phone': fullPhone,
            if (dob != null) 'date_of_birth': _dobIso(dob!),
          },
        );
        if (referralC.text.trim().isNotEmpty) {
          store.pendingReferralCode = ReferralRules.normalizeCode(
            referralC.text,
          );
        }
        store
          ..name = _normalizeName(nameC.text)
          ..email = email
          ..phone = fullPhone
          ..dateOfBirth = dob;
        if (res.session == null || res.user?.emailConfirmedAt == null) {
          store.loggedIn = false;
          await store.save();
          if (!mounted) return;
          setState(() => busy = false);
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ConfirmEmailPage(email: email)),
          );
          return;
        }
        await _syncProfile();
      } else {
        final res = await auth.signInWithPassword(
          email: email,
          password: passC.text,
        );
        if (res.user?.emailConfirmedAt == null) {
          await auth.signOut();
          store.loggedIn = false;
          await store.save();
          if (!mounted) return;
          setState(() => busy = false);
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ConfirmEmailPage(email: email)),
          );
          return;
        }
        store.email = email;
        await _syncProfile(fetch: true);
      }
      store.loggedIn = true;
      await store.ensureReferralCode();
      if (store.pendingReferralCode.isNotEmpty) {
        await store.claimReferral(store.pendingReferralCode);
      }
      await store.grantWelcomePointsOnce();
      await store.save();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Shell()),
      );
    } on AuthException catch (e) {
      if (mounted &&
          (e.message.contains('not confirmed') ||
              e.message.contains('Email not confirmed'))) {
        store.loggedIn = false;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ConfirmEmailPage(email: emailC.text.trim()),
          ),
        );
      } else if (mounted) {
        snack(context, _authMsg(e.message));
      }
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
          store.dateOfBirth =
              DateTime.tryParse('${row['date_of_birth'] ?? ''}') ??
              store.dateOfBirth;
          store.points = (row['points'] as num?)?.toInt() ?? store.points;
          store.lifetimePoints =
              (row['lifetime_points'] as num?)?.toInt() ?? store.lifetimePoints;
          return;
        }
      }
      final base = {
        'id': uid,
        'full_name': store.name,
        'email': store.email,
        'phone': store.phone,
        'points': store.points,
        'lifetime_points': store.lifetimePoints,
      };
      try {
        await db.upsert({
          ...base,
          if (store.dateOfBirth != null)
            'date_of_birth': _dobIso(store.dateOfBirth!),
        });
      } catch (_) {
        await db.upsert(base);
      }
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
      body: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/images/hero.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(0, -0.55),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
              child: Container(color: const Color(0x595C2440)),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.34, 0.62, 1],
                  colors: [
                    Color(0x805C2440),
                    Color(0x665C2440),
                    Color(0xCCFBF6EF),
                    cream,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: const AnimatedDove(size: 84, flying: true)),
                    const SizedBox(height: 18),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
                          decoration: BoxDecoration(
                            color: const Color(0xF2FBF6EF),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: const Color(0x66C4964A)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x335C2440),
                                blurRadius: 28,
                                offset: Offset(0, 12),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TrText(
                                register
                                    ? 'أهلاً بيك في قُمرية'
                                    : 'مرحباً بعودتك',
                                style: head(30, plum),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              const TrText(
                                'حسابك يحفظ طلباتك وعناوينك وكوبوناتك',
                                style: TextStyle(color: muted),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 18),
                              // Segmented toggle
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: line),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x14B06242),
                                      blurRadius: 14,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    for (final r in [true, false])
                                      Expanded(
                                        child: Pressable(
                                          onTap: () =>
                                              setState(() => register = r),
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 300,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              gradient: register == r
                                                  ? plumGradient
                                                  : null,
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                            ),
                                            child: TrText(
                                              r ? 'حساب جديد' : 'تسجيل الدخول',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: register == r
                                                    ? Colors.white
                                                    : muted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 20),
                              if (register) ...[
                                _field(
                                  nameC,
                                  'الاسم الأول والأخير',
                                  Icons.person_outline,
                                  hint: 'مثال: فريدة يوسف',
                                  v: (s) => (s == null || !_isFullName(s))
                                      ? _fullNameError
                                      : null,
                                ),
                                const SizedBox(height: 14),
                              ],
                              _field(
                                emailC,
                                'البريد الإلكتروني',
                                Icons.mail_outline,
                                keyboard: TextInputType.emailAddress,
                                v: (s) =>
                                    (s == null ||
                                        !s.contains('@') ||
                                        !s.contains('.'))
                                    ? 'اكتبي بريداً إلكترونياً صحيحاً'
                                    : null,
                              ),
                              const SizedBox(height: 14),
                              if (register) ...[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 128,
                                      child: DropdownButtonFormField<String>(
                                        initialValue: dialCode,
                                        decoration: InputDecoration(
                                          labelText: tr('الدولة'),
                                          prefixIcon: Icon(
                                            Icons.public,
                                            color: plum,
                                          ),
                                        ),
                                        items: dialCodes
                                            .map(
                                              (c) => DropdownMenuItem(
                                                value: c.$1,
                                                child: TrText(
                                                  '${c.$2} ${c.$1}',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (v) => setState(
                                          () => dialCode = v ?? '+249',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _field(
                                        phoneC,
                                        'رقم التلفون',
                                        Icons.phone_outlined,
                                        hint: '9xxxxxxxx',
                                        keyboard: TextInputType.phone,
                                        v: (s) {
                                          final d = (s ?? '').replaceAll(
                                            RegExp(r'[^0-9]'),
                                            '',
                                          );
                                          return (d.length < 7 || d.length > 12)
                                              ? 'اكتبي رقم تلفون صحيح بدون كود الدولة'
                                              : null;
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                              ],
                              if (register) ...[
                                FormField<DateTime>(
                                  validator: (_) => dob == null
                                      ? 'اختاري تاريخ ميلادك، بنحتاجه لكوبون عيد ميلادك'
                                      : null,
                                  builder: (field) => InkWell(
                                    onTap: () async {
                                      await pickDob();
                                      field.didChange(dob);
                                    },
                                    borderRadius: BorderRadius.circular(16),
                                    child: InputDecorator(
                                      decoration: InputDecoration(
                                        labelText: tr('تاريخ الميلاد'),
                                        prefixIcon: const Icon(
                                          Icons.cake_outlined,
                                          color: plum,
                                        ),
                                        suffixIcon: const Icon(
                                          Icons.calendar_month_outlined,
                                          color: muted,
                                        ),
                                        errorText: field.errorText,
                                      ),
                                      child: TrText(
                                        _dobLabel(dob),
                                        style: TextStyle(
                                          color: dob == null ? muted : ink,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              if (register) ...[
                                _field(
                                  referralC,
                                  'كود دعوة صديقة (اختياري)',
                                  Icons.card_giftcard_outlined,
                                  hint: 'مثال: GMR-7K2P9Q',
                                  v: (s) =>
                                      (s == null ||
                                          s.trim().isEmpty ||
                                          ReferralRules.isValidCode(s))
                                      ? null
                                      : 'كود الدعوة ما صحيح',
                                ),
                                const SizedBox(height: 14),
                              ],
                              TextFormField(
                                controller: passC,
                                obscureText: obscure,
                                validator: (s) => (s == null || s.length < 8)
                                    ? '8 أحرف على الأقل'
                                    : null,
                                decoration: InputDecoration(
                                  labelText: tr('كلمة المرور'),
                                  prefixIcon: const Icon(
                                    Icons.lock_outline,
                                    color: plum,
                                  ),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      obscure
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                      color: muted,
                                    ),
                                    onPressed: () =>
                                        setState(() => obscure = !obscure),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),
                              GradientButton(
                                register ? 'إنشاء الحساب' : 'تسجيل الدخول',
                                icon: Icons.arrow_back_rounded,
                                busy: busy,
                                onTap: submit,
                              ),
                              if (register) ...[
                                const SizedBox(height: 12),
                                const TrText(
                                  'بنرسل ليك رابط تأكيد على بريدك الإلكتروني',
                                  style: TextStyle(color: muted),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                              if (!register)
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton(
                                    onPressed: busy ? null : forgotPassword,
                                    child: const TrText(
                                      'نسيت كلمة السر؟',
                                      style: TextStyle(
                                        color: plum,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              TextButton(
                                onPressed: () =>
                                    setState(() => register = !register),
                                child: TrText(
                                  register
                                      ? 'عندك حساب؟ سجّلي دخولك'
                                      : 'جديدة؟ أنشئي حسابك',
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
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    String? hint,
    String? Function(String?)? v,
  }) {
    return TextFormField(
      controller: c,
      keyboardType: keyboard,
      validator: v,
      decoration: InputDecoration(
        labelText: tr(label),
        hintText: hint == null ? null : tr(hint),
        prefixIcon: Icon(icon, color: plum),
        suffixIcon: clearSuffix(c),
      ),
    );
  }
}

/// Blocks the app until the email is confirmed: resend + recheck on
/// resume / button. Only a confirmed account enters.
class ConfirmEmailPage extends StatefulWidget {
  final String email;
  const ConfirmEmailPage({super.key, required this.email});
  @override
  State<ConfirmEmailPage> createState() => _ConfirmEmailPageState();
}

class _ConfirmEmailPageState extends State<ConfirmEmailPage>
    with WidgetsBindingObserver {
  bool busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    try {
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession != null) await auth.refreshSession();
      final user = auth.currentUser;
      if (user != null && user.emailConfirmedAt != null && mounted) {
        store.loggedIn = true;
        await store.save();
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const Shell()),
        );
      }
    } catch (_) {}
  }

  Future<void> _resend() async {
    setState(() => busy = true);
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: widget.email,
      );
      if (mounted) snack(context, 'أرسلنا رابط التأكيد مرة أخرى، راجعي بريدك');
    } catch (_) {
      if (mounted) snack(context, 'تعذر الإرسال حالياً، حاولي بعد قليل');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: AnimatedDove(size: 110, flying: true)),
            const SizedBox(height: 18),
            TrText(
              'تأكيد البريد',
              textAlign: TextAlign.center,
              style: head(28, plum),
            ),
            const SizedBox(height: 12),
            TrText(
              'أرسلنا رابط تأكيد إلى ${widget.email}. افتحي بريدك واضغطي الرابط، وبعدها ارجعي هنا. ما حتقدري تدخلي التطبيق قبل تأكيد البريد.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, height: 1.7),
            ),
            const SizedBox(height: 26),
            GradientButton(
              'أكّدت بريدي، دخول',
              icon: Icons.check_circle_rounded,
              busy: busy,
              onTap: () async {
                await _check();
                if (mounted && !store.loggedIn) {
                  snack(
                    context,
                    'لسة ما اتأكد البريد. اضغطي رابط التأكيد في إيميلك أولاً، أو سجّلي دخولك بعد التأكيد',
                  );
                }
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: busy ? null : _resend,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                foregroundColor: plum,
                side: const BorderSide(color: plum),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const TrText('إعادة إرسال رابط التأكيد'),
            ),
            TextButton(
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const AuthPage()),
              ),
              child: const TrText('رجوع لتسجيل الدخول'),
            ),
          ],
        ),
      ),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  static const pages = [HomePage(), CartPage(), OrdersPage(), AccountPage()];
  static const items = [
    (Icons.home_rounded, 'الرئيسية'),
    (Icons.shopping_bag_rounded, 'السلة'),
    (Icons.receipt_long_rounded, 'طلباتي'),
    (Icons.person_rounded, 'حسابي'),
  ];
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.02),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        ),
        child: KeyedSubtree(key: ValueKey(tab), child: pages[tab]),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [
            BoxShadow(
              color: Color(0x1F5C2440),
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: Pressable(
                      onTap: () => setState(() => tab = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          gradient: tab == i ? plumGradient : null,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: store,
                              builder: (_, _) => Badge(
                                isLabelVisible: i == 1 && store.cart.isNotEmpty,
                                label: TrText('${store.cart.length}'),
                                backgroundColor: terracotta,
                                child: AnimatedScale(
                                  scale: tab == i ? 1.15 : 1,
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.elasticOut,
                                  child: Icon(
                                    items[i].$1,
                                    color: tab == i
                                        ? const Color(0xFFFFE1BE)
                                        : muted,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            TrText(
                              items[i].$2,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: tab == i ? Colors.white : muted,
                              ),
                            ),
                          ],
                        ),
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
}

class CategoryPage extends StatelessWidget {
  final String title;
  final List<Product> products;
  final String category;
  final Future<void> Function(String id, [Product? fallback])? onFetch;
  const CategoryPage({
    super.key,
    required this.title,
    required this.products,
    this.category = '',
    this.onFetch,
  });
  @override
  Widget build(BuildContext context) {
    final curated = category.isEmpty
        ? const <(String, String, String)>[]
        : curatedForToday(category);
    return Scaffold(
      appBar: AppBar(title: TrText(title, style: head(25, plum))),
      body: products.isEmpty && curated.isEmpty
          ? emptyState(
              Icons.search_off_rounded,
              'ما لقينا قطع مطابقة',
              'جرّبي كلمة تانية، أو الصقي رابط القطعة أو Item ID في الرئيسية',
            )
          : CustomScrollView(
              slivers: [
                if (curated.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                      child: TrText('مختارات شي إن لليوم', style: head(21, plum)),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: TrText(
                        'مختارات $category لليوم، اضغطي ونشوف ليك سعرها بعد الخصم',
                        style: const TextStyle(color: muted, height: 1.6),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    sliver: SliverGrid.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 14,
                            childAspectRatio: 1.15,
                          ),
                      itemCount: curated.length,
                      itemBuilder: (_, i) {
                        final it = curated[i];
                        return Pressable(
                          onTap: onFetch == null ? null : () => onFetch!(it.$1, curatedProduct(it)),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: plumGradient,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Image.asset(
                                      curatedAsset(it),
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TrText(
                                  it.$2,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                TrText(
                                  '${it.$3} · اضغطي للسعر الحالي بعد الخصم',
                                  style: const TextStyle(
                                    color: Color(0xFFFFE9D6),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 4),
                      child: TrText('من تشكيلة قُمرية', style: head(21, plum)),
                    ),
                  ),
                ],
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 16,
                          childAspectRatio: 0.56,
                        ),
                    itemCount: products.length,
                    itemBuilder: (_, i) => RiseIn(
                      index: i % 6,
                      child: ProductCard(products[i], width: double.infinity),
                    ),
                  ),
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

/// Curated real SHEIN products per category (goods_ids from live
/// listings). Rotates daily; tapping fetches the live product/price
/// via the resolver. Grow by adding ids per category.
const curatedSheinPool = <(String, String, String)>[
  // عبايات
  ('47180113', 'عباية دانتيل محتشمة', 'عبايات'),
  ('277962345', 'عباية سوداء واسعة', 'عبايات'),
  ('56627394', 'عباية تطريز عربي', 'عبايات'),
  ('519336237', 'طقم خمار وعباية', 'عبايات'),
  ('525915410', 'عباية بليسيه واسعة', 'عبايات'),
  ('487256314', 'طقم خمار وعباية واسعة', 'عبايات'),
  ('222912004', 'عباية مفتوحة مع حجاب', 'عبايات'),
  ('452208450', 'عباية بغطاء رأس', 'عبايات'),
  ('43983092', 'طقم عباية كيمونو', 'عبايات'),
  ('33426100', 'عباية مشجرة بأكمام واسعة', 'عبايات'),
  ('31702968', 'عباية مطرزة أنيقة', 'عبايات'),
  ('49722217', 'عباية مشجرة محتشمة', 'عبايات'),
  ('33988652', 'جلابية مطبوعة طويلة', 'عبايات'),
  ('28338183', 'عباية سوداء بتطريز', 'عبايات'),
  ('12377274', 'طقم عباية وفستان', 'عبايات'),
  // فساتين
  ('38376535', 'فستان عربي محتشم', 'فساتين'),
  ('583053172', 'قفطان مطرز للمناسبات', 'فساتين'),
  ('455705360', 'فستان ساتان محتشم', 'فساتين'),
  ('63413374', 'فستان عربي بدانتيل', 'فساتين'),
  ('33495395', 'فستان يومي واسع', 'فساتين'),
  ('18786876', 'قفطان مشجر واسع', 'فساتين'),
  ('28432821', 'فستان مخطط بأكمام واسعة', 'فساتين'),
  ('31006530', 'جلابية مطرزة ملونة', 'فساتين'),
  ('41621117', 'فستان ماكسي مشجر', 'فساتين'),
  ('40971626', 'فستان ماكسي متدرج', 'فساتين'),
  ('486451017', 'فستان ماكسي بدانتيل', 'فساتين'),
  // أحذية
  ('30563623', 'سنيكرز كاجوال مريح', 'أحذية'),
  ('553417355', 'حذاء رياضي وردي', 'أحذية'),
  ('27272838', 'حذاء مسطح أنيق', 'أحذية'),
  ('31839162', 'حذاء مسطح مطرز', 'أحذية'),
  ('23651421', 'حذاء كعب للسهرة', 'أحذية'),
  ('92764358', 'لوفرز مريح يومي', 'أحذية'),
  ('37867658', 'حذاء مشي مريح', 'أحذية'),
  ('34182548', 'سنيكرز صيفي خفيف', 'أحذية'),
  ('34753297', 'حذاء ماء خفيف', 'أحذية'),
  // شنط
  ('36135678', 'شنطة كتف واسعة عملية', 'شنط'),
  ('37825028', 'طقم شنط بنقشة جلد', 'شنط'),
  ('35900310', 'شنطة صغيرة لامعة', 'شنط'),
  ('476861198', 'شنطة مربعة أنيقة', 'شنط'),
  ('17939021', 'شنطة كروس عتيقة', 'شنط'),
  // إكسسوارات
  ('39063339', 'طقم مجوهرات ورد ذهبي', 'إكسسوارات'),
  ('495296294', 'طقم كريستال برقوقي', 'إكسسوارات'),
  ('39386854', 'طقم سلسلة وأقراط ذهبي', 'إكسسوارات'),
  ('41716074', 'طقم مجوهرات قطرة', 'إكسسوارات'),
  ('38770098', 'طقم كريستال وردي', 'إكسسوارات'),
  ('73797137', 'طقم لؤلؤ بسيط', 'إكسسوارات'),
  ('504097411', 'طقم بوهيمي بورق قيقب', 'إكسسوارات'),
  ('545046093', 'طقم مجوهرات فاخر', 'إكسسوارات'),
  ('37419929', 'طقم هندسي ذهبي', 'إكسسوارات'),
  // أطفال
  ('36025814', 'فستان بناتي مشجر واسع', 'أطفال'),
  ('23997672', 'فستان بناتي مشجر بياقة', 'أطفال'),
  ('574821972', 'فستان سهرة بناتي دانتيل', 'أطفال'),
  ('35609622', 'فستان أميرة بناتي', 'أطفال'),
  ('16712842', 'فستان بناتي بدانتيل', 'أطفال'),
  ('132867462', 'فستان بناتي ساتان', 'أطفال'),
  ('14869069', 'فستان أميرة مطرز', 'أطفال'),
  ('29427366', 'فستان بناتي بورد ثلاثي', 'أطفال'),
  ('30478543', 'فستان بناتي جاكار', 'أطفال'),
  ('74428498', 'فستان بيبي ساتان', 'أطفال'),
];

/// Today's rotating curated selection for a category (date-seeded).
List<(String, String, String)> curatedForToday(
  String category, {
  int take = 8,
}) {
  final now = DateTime.now();
  final seed = now.year * 10000 + now.month * 100 + now.day;
  final pool = curatedSheinPool.where((e) => e.$3 == category).toList()
    ..shuffle(math.Random(seed + category.hashCode));
  return pool.take(take).toList();
}

/// Bundled image that actually matches the category (audited):
/// shoes = accessories 1/2/7, bags = 3/4/8, jewellery/hair = 5/6/9.
String curatedAsset((String, String, String) it) {
  final pool = curatedSheinPool.where((e) => e.$3 == it.$3).toList();
  final idx = pool.indexWhere((e) => e.$1 == it.$1);
  final n = (idx < 0 ? 0 : idx) % 9 + 1;
  return switch (it.$3) {
    'عبايات' => 'assets/images/catalog/abayas-$n.jpg',
    'فساتين' => 'assets/images/catalog/dresses-$n.jpg',
    'أطفال' => 'assets/images/catalog/kids-$n.jpg',
    'أحذية' => 'assets/images/catalog/shoes-$n.jpg',
    'شنط' => 'assets/images/catalog/bags-$n.jpg',
    'إكسسوارات' => 'assets/images/catalog/jewellery-$n.jpg',
    _ => 'assets/images/catalog/dresses-$n.jpg',
  };
}

/// Bundled fallback product for a curated item: exact SHEIN id preserved,
/// matched image and a category price, so a tap always opens the product
/// even if live fetch fails.
Product curatedProduct((String, String, String) it) {
  final same = catalogue.where((p) => p.category == it.$3).toList();
  final base = same.isEmpty ? catalogue.first : same[(int.tryParse(it.$1) ?? 0) % same.length];
  return Product(
    'shein-${it.$1}',
    it.$2,
    'قطعة مختارة ليك من شي إن، بسعر البيع بعد الخصم. اختاري المقاس واللون المناسب',
    curatedAsset(it),
    base.priceSar,
    oldPriceSar: base.oldPriceSar,
    category: it.$3,
    sizes: base.sizes,
    colors: base.colors,
    goodsId: it.$1,
  );
}

class _HomePageState extends State<HomePage> {
  final codeC = TextEditingController();
  final searchC = TextEditingController();
  final bannerC = PageController(viewportFraction: 0.92);
  Timer? _auto, _tick;
  int banner = 0;
  bool busy = false, refreshing = false;
  int seed = 0;
  Duration left = Duration.zero;

  static const banners = [
    (
      'assets/images/hero.webp',
      'تشكيلة المناسبات',
      'فساتين تليق بفرحتك، خصومات لحد 35%',
      'فساتين',
    ),
    (
      'assets/images/abaya.webp',
      'عبايات راقية',
      'تطريز جميل وقماش انسيابي خفيف',
      'عبايات',
    ),
    (
      'assets/images/splash-hero.webp',
      'قطعتك من شي إن',
      'الصقي الرابط وخلّي الباقي علينا',
      '',
    ),
  ];
  static const cats = [
    ('فساتين', 'assets/images/catalog/dresses-5.jpg'),
    ('عبايات', 'assets/images/catalog/abayas-1.jpg'),
    ('أحذية', 'assets/images/catalog/shoes-1.jpg'),
    ('شنط', 'assets/images/catalog/bags-1.jpg'),
    ('إكسسوارات', 'assets/images/catalog/jewellery-1.jpg'),
    ('أطفال', 'assets/images/catalog/kids-1.jpg'),
  ];

  @override
  void initState() {
    super.initState();
    _calcLeft();
    _auto = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !bannerC.hasClients) return;
      banner = (banner + 1) % banners.length;
      bannerC.animateToPage(
        banner,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
      );
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(_calcLeft);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _tierUpgradePopup();
      _welcomePopup();
    });
  }

  Future<void> _tierUpgradePopup() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt('lastTier') ?? store.tierIndex;
    await prefs.setInt('lastTier', store.tierIndex);
    if (store.tierIndex <= last || !mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AnimatedDove(size: 96, flying: true),
            TrText(
              'مبروك! بقيتي عضوية ${store.tierName}',
              textAlign: TextAlign.center,
              style: head(23, plum),
            ),
            const SizedBox(height: 8),
            TrText(
              store.tier.benefit,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, height: 1.6),
            ),
            const SizedBox(height: 18),
            GradientButton(
              'استعملي كوبون العضوية',
              icon: Icons.workspace_premium_rounded,
              onTap: () async {
                final err = await store.claimTierCoupon();
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  snack(context, err ?? 'طُبّق كوبون عضويتك على سلتك');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _welcomePopup() async {
    final prefs = await SharedPreferences.getInstance();
    final nextAt = prefs.getInt('surpriseNextAt') ?? 0;
    final isFirst = prefs.getBool('surpriseSeen') != true;
    if (!isFirst && DateTime.now().millisecondsSinceEpoch < nextAt) return;
    await prefs.setBool('surpriseSeen', true);
    final gapDays = 2 + (DateTime.now().microsecondsSinceEpoch % 4);
    await prefs.setInt('surpriseNextAt',
        DateTime.now().add(Duration(days: gapDays)).millisecondsSinceEpoch);
    final shownCount = (prefs.getInt('surpriseCount') ?? 0) + 1;
    await prefs.setInt('surpriseCount', shownCount);
    // Escalating level: every win raises the next prize.
    final level = (prefs.getInt('surpriseLevel') ?? 0).clamp(0, 3);
    if (!mounted) return;
    final firstName = store.name.trim().split(' ').first;
    final title = firstName.isEmpty
        ? 'وين وقفت القُمرية؟'
        : 'وين وقفت القُمرية يا $firstName؟';
    // Logical choice: dove perches, branches shuffle, pick her branch.
    var phase = 'watch'; // watch -> shuffle -> choose -> done
    var order = [0, 1, 2]; // card ids by slot; dove hides under card 0
    int? picked;
    String? result;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'لعبة قُمرية',
      transitionDuration: const Duration(milliseconds: 450),
      transitionBuilder: (_, anim, _, child) => ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      ),
      pageBuilder: (ctx, _, _) => StatefulBuilder(
        builder: (ctx, setDlg) {
          Future<void> startShuffle() async {
            setDlg(() => phase = 'shuffle');
            final rnd = math.Random(DateTime.now().microsecondsSinceEpoch);
            for (var i = 0; i < 3; i++) {
              await Future.delayed(const Duration(milliseconds: 650));
              if (!ctx.mounted) return;
              final a = rnd.nextInt(3);
              var b = rnd.nextInt(3);
              if (b == a) b = (b + 1) % 3;
              setDlg(() {
                final t = order[a];
                order[a] = order[b];
                order[b] = t;
              });
            }
            await Future.delayed(const Duration(milliseconds: 500));
            if (ctx.mounted) setDlg(() => phase = 'choose');
          }

          Future<void> pick(int slot) async {
            if (phase != 'choose') return;
            setDlg(() {
              picked = slot;
              phase = 'done';
            });
            if (order[slot] == 0) {
              final code = await store.awardGameCoupon(level);
              await prefs.setInt('surpriseLevel', (level + 1).clamp(0, 3));
              if (ctx.mounted) setDlg(() => result = code);
            } else {
              if (ctx.mounted) setDlg(() => result = 'NONE');
            }
          }

          final pct = SurpriseGame.percentForLevel(level);
          return Dialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
            backgroundColor: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(34),
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [Color(0xFF5B1F4E), Color(0xFF8E2A6B), Color(0xFFD96C4A)],
                  ),
                ),
                child: Stack(
                  children: [
                    if (result != null && result != 'NONE')
                      const Positioned.fill(child: _Confetti()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 26),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: IconButton(
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded,
                                  color: Colors.white),
                            ),
                          ),
                          const AnimatedDove(size: 76, flying: true),
                          TrText(title,
                              textAlign: TextAlign.center,
                              style: head(27, Colors.white)),
                          const SizedBox(height: 10),
                          TrText(
                            switch (phase) {
                              'watch' =>
                                'ركّزي مع القُمرية، حتقيف على غصن وبعدها الأغصان حتتبدل. اختاري غصنها الصحيح واربحي خصم $pct% لو طلبتي خلال 60 دقيقة.',
                              'shuffle' => 'الأغصان بتتبدل... تابعيها بعينك',
                              'choose' => 'هسي اختاري الغصن الوقفت عليه القُمرية',
                              _ => result == 'NONE'
                                  ? 'ما كانت هنا، القُمرية كانت على الغصن المظلل. جربي تاني في المفاجأة الجاية.'
                                  : 'مبروك! اخترتي صح وربحتي كوبون $result، مطبق على سلتك. اطلبي خلال 60 دقيقة عشان يفضل الخصم الإضافي.',
                            },
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: Colors.white,
                                height: 1.6,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                shadows: [
                                  Shadow(color: Color(0x99000000), blurRadius: 6)
                                ]),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            height: 118,
                            width: 300,
                            child: Stack(
                              children: [
                                for (var card = 0; card < 3; card++)
                                  AnimatedPositioned(
                                    key: ValueKey('branch-$card'),
                                    duration: const Duration(milliseconds: 550),
                                    curve: Curves.easeInOutCubic,
                                    left: order.indexOf(card) * 104.0,
                                    top: 0,
                                    child: Pressable(
                                      onTap: () => pick(order.indexOf(card)),
                                      child: Container(
                                        width: 92,
                                        height: 118,
                                        decoration: BoxDecoration(
                                          color: phase == 'done' && card == 0
                                              ? const Color(0xFFFFE3C2)
                                              : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(22),
                                          border: Border.all(
                                            color: phase == 'done' &&
                                                    picked != null &&
                                                    order[picked!] == card &&
                                                    card != 0
                                                ? Colors.redAccent
                                                : const Color(0xFFE3B86B),
                                            width: 2.5,
                                          ),
                                          boxShadow: const [
                                            BoxShadow(
                                                color: Color(0x33000000),
                                                blurRadius: 10,
                                                offset: Offset(0, 5))
                                          ],
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if ((phase == 'watch' ||
                                                    phase == 'done') &&
                                                card == 0)
                                              Image.asset(
                                                  'assets/images/logo-transparent.png',
                                                  height: 52)
                                            else
                                              const Icon(
                                                  Icons.eco_rounded,
                                                  color: terracotta,
                                                  size: 40),
                                            const SizedBox(height: 6),
                                            TrText('غصن ${card + 1}',
                                                style: const TextStyle(
                                                    color: plum,
                                                    fontWeight:
                                                        FontWeight.w800)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                          if (phase == 'done' && result != null && result != 'NONE' && store.gameCouponExpiresAt != null) ...[
                            const SizedBox(height: 14),
                            GameCountdown(expiresAt: store.gameCouponExpiresAt!, light: true),
                            const SizedBox(height: 6),
                          ],
                          if (phase == 'watch')
                            GradientButton('ابدئي، أنا مركزة',
                                icon: Icons.visibility_rounded,
                                onTap: startShuffle)
                          else if (phase == 'done' && result != null)
                            GradientButton('تمام، نبدأ التسوق',
                                icon: Icons.shopping_bag_rounded,
                                onTap: () => Navigator.pop(ctx)),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const TrText('أتصفح أولاً',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700)),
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
    );
  }

  void _calcLeft() {
    final now = DateTime.now();
    left = DateTime(now.year, now.month, now.day + 1).difference(now);
  }

  @override
  void dispose() {
    _auto?.cancel();
    _tick?.cancel();
    bannerC.dispose();
    codeC.dispose();
    searchC.dispose();
    super.dispose();
  }

  int get _daySeed {
    final now = DateTime.now();
    return now.year * 10000 + now.month * 100 + now.day;
  }

  /// Today's limited selection: modest wide dresses/abayas only,
  /// reshuffled daily by date seed so the home changes every day.
  List<Product> get todayPool {
    final pool =
        catalogue
            .where((p) => p.category == 'فساتين' || p.category == 'عبايات')
            .toList()
          ..shuffle(math.Random(_daySeed + seed));
    return pool.take(12).toList();
  }

  List<Product> rail(bool Function(Product) test, int n) {
    final list = todayPool.where(test).toList();
    if (list.length < 4) {
      list.addAll(todayPool.where((p) => !list.contains(p)));
    }
    return list.take(n).toList();
  }

  void openCategory(String title, List<Product> list, {String category = ''}) =>
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CategoryPage(
            title: title,
            products: list,
            category: category,
            onFetch: fetchInput,
          ),
        ),
      );

  Future<void> _openSearch() async {
    final q = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 22, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TrText('بتفتشي على شنو؟', style: head(24, plum)),
            const SizedBox(height: 14),
            TextField(
              controller: searchC,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => Navigator.pop(ctx, v),
              decoration: InputDecoration(
                hintText: tr('فستان، عباية، شنطة...'),
                prefixIcon: Icon(Icons.search_rounded, color: plum),
                suffixIcon: clearSuffix(searchC),
              ),
            ),
            const SizedBox(height: 14),
            GradientButton('ابحثي', icon: Icons.search_rounded,
                onTap: () => Navigator.pop(ctx, searchC.text)),
          ],
        ),
      ),
    );
    if (q != null) search(q);
  }

  void search(String q) {
    q = q.trim();
    if (q.isEmpty) return;
    openCategory(
      'نتائج بحث اليوم',
      todayPool
          .where((p) => p.name.contains(q) || p.category.contains(q))
          .toList(),
    );
  }

  Future<void> openCode() async {
    final t = codeC.text.trim();
    if (t.length < 5 || sheinUrlFor(t) == null) {
      snack(context, 'الصقي رابط القطعة أو Item ID');
      return;
    }
    await fetchInput(t);
  }

  Future<void> fetchInput(String t, [Product? fallback]) async {
    setState(() => busy = true);
    try {
      // WebView only: the Edge function returned wrong/recommended
      // products (e.g. eyelashes for a dress code) and SHEIN blocks
      // server IPs anyway. The customer's own connection is the source.
      if (!mounted) return;
      final Map? d = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(builder: (_) => SheinResolverPage(input: t)),
      );
      if (d == null) throw Exception('not_resolved');
      final sizes = (d['sizes'] as List?)?.cast<String>() ?? <String>[];
      final colorOptions = sanitizeColorOptions(
        ((d['colorOptions'] as List?) ?? const []).whereType<Map>(),
      );
      final colors = colorOptions.map((e) => e['name']!).toList();
      final product = Product(
        'shein-${d['goodsId'] ?? t}',
        '${d['title']}',
        colors.isEmpty
            ? 'قطعة من شي إن، اختاري المقاس المناسب'
            : 'الألوان المتاحة: ${colors.map(tr).join('، ')}',
        '${d['image']}',
        (d['priceSar'] as num),
        oldPriceSar: ((d['oldPriceSar'] as num?) ?? 0) > (d['priceSar'] as num)
            ? d['oldPriceSar'] as num
            : null,
        sizes: sizes.isEmpty ? const ['S', 'M', 'L', 'XL', '2XL'] : sizes,
        colors: colors,
        colorOptions: colorOptions,
        goodsId: '${d['goodsId'] ?? ''}',
        images: dedupeImages(
          ((d['images'] as List?) ?? const [])
              .map((e) => '$e')
              .where((e) => e.startsWith('http'))
              .toList(),
        ),
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProductPage(product: product)),
      );
      if (d['staleCache'] == true) {
        snack(
          context,
          'شي إن أخّر الجلب، دي آخر بيانات عندنا للقطعة وبنأكد السعر قبل الطلب',
        );
      }
    } catch (_) {
      if (mounted && fallback != null) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ProductPage(product: fallback)),
        );
      } else if (mounted) {
        snack(
          context,
          'ما قدرنا نجيب القطعة، تأكدي من الرابط أو Item ID وحاولي مرة أخرى',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _curatedRail() {
    final pool = List.of(curatedSheinPool)..shuffle(math.Random(_daySeed + 7));
    final today = pool.take(8).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionTitle(
          'مختارات شي إن لليوم',
          sub: 'مختارات محتشمة لليوم، اضغطي ونشوف ليك سعرها بعد الخصم',
        ),
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: today.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final it = today[i];
              return Pressable(
                onTap: busy ? null : () => fetchInput(it.$1, curatedProduct(it)),
                child: Container(
                  width: 150,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: plumGradient,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset(
                            curatedAsset(it),
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TrText(
                        it.$2,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      TrText(
                        '${it.$3} · السعر الحالي بعد الخصم عند الضغط',
                        style: const TextStyle(
                          color: Color(0xFFFFE9D6),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _rail(String title, String sub, List<Product> list) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      sectionTitle(title, sub: sub, onMore: () => openCategory(title, list)),
      SizedBox(
        height: 292,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(width: 14),
          itemBuilder: (_, i) => RiseIn(index: i, child: ProductCard(list[i])),
        ),
      ),
    ],
  );

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final name = store.name.trim().split(' ').first;
    return RefreshIndicator(
      color: plum,
      onRefresh: () async {
        setState(() => refreshing = true);
        await Future.delayed(const Duration(milliseconds: 900));
        if (mounted) {
          setState(() {
            seed = DateTime.now().millisecondsSinceEpoch % 100000;
            refreshing = false;
          });
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          // Header
          Container(
            padding: EdgeInsets.fromLTRB(20, top + 14, 20, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF7E8DC), cream],
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const AnimatedDove(size: 54),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TrText(
                            name.isEmpty
                                ? 'أهلاً بيك في قُمرية'
                                : 'أهلاً $name',
                            style: head(23, plum),
                          ),
                          const TrText(
                            'شنو القطعة البتفتشي عليها الليلة؟',
                            style: TextStyle(color: muted, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                    Pressable(
                      onTap: () => store.setLanguage(isEnglish ? 'ar' : 'en'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: line),
                        ),
                        child: Text(
                          isEnglish ? 'عربي' : 'EN',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: plum),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Pressable(
                      onTap: _openSearch,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: line),
                        ),
                        child: const Icon(Icons.search_rounded, color: plum, size: 19),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Code/link card
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: plumGradient,
                borderRadius: BorderRadius.circular(26),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x405C2440),
                    blurRadius: 22,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: -26,
                    top: -34,
                    child: Container(
                      width: 110,
                      height: 84,
                      decoration: const BoxDecoration(
                        color: Color(0x1FFFE1BE),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: const BoxDecoration(
                              gradient: goldGradient,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.link_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TrText(
                                  'الصقي رابط قطعتك من شي إن',
                                  style: head(21, Colors.white),
                                ),
                                const TrText(
                                  'ونجيبها ليك بسعرها بعد الخصم، لحد بابك',
                                  style: TextStyle(
                                    color: Color(0xFFF3D9E4),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: codeC,
                        minLines: 1,
                        maxLines: 2,
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) => busy ? null : openCode(),
                        style: const TextStyle(fontSize: 17),
                        decoration: InputDecoration(
                          hintText: tr('الصقي الرابط أو Item ID هنا'),
                          prefixIcon: Icon(Icons.content_paste_rounded, color: plum),
                          suffixIcon: clearSuffix(codeC),
                          contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 22),
                        ),
                      ),
                      const SizedBox(height: 14),
                      GradientButton(
                        busy ? 'بنجيب قطعتك...' : 'جيبي قطعتك',
                        icon: Icons.shopping_bag_rounded,
                        onTap: busy ? null : openCode,
                      ),
                      if (busy) ...[
                        const SizedBox(height: 14),
                        const Shimmer(height: 12, radius: 99),
                        const SizedBox(height: 8),
                        const TrText(
                          'بنجيب قطعتك...',
                          style: TextStyle(color: Color(0xFFFFE1BE)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Pressable(
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const LearnGomriyaPage())),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFFE3C2), Color(0xFFFFF3E2)]),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFF0D3AC)),
                ),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: const BoxDecoration(gradient: plumGradient, shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TrText('اتعلمي قُمرية في ثواني', style: head(16, plum)),
                      const TrText('الجلب والشراء والتتبع والكوبونات والعضويات',
                          style: TextStyle(color: muted, fontSize: 12.5)),
                    ],
                  )),
                  backArrowIcon(color: terracotta, size: 18),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 26),
          // Categories
          sectionTitle('تسوقي حسب القسم'),
          SizedBox(
            height: 108,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: cats.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (_, i) => RiseIn(
                index: i,
                child: Pressable(
                  onTap: () => openCategory(
                    cats[i].$1,
                    catalogue.where((p) => p.category == cats[i].$1).toList(),
                    category: cats[i].$1,
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          gradient: goldGradient,
                          shape: BoxShape.circle,
                        ),
                        child: CircleAvatar(
                          radius: 34,
                          backgroundImage: AssetImage(cats[i].$2),
                        ),
                      ),
                      const SizedBox(height: 7),
                      TrText(
                        cats[i].$1,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: plum,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (refreshing)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                children: [
                  Shimmer(height: 22),
                  SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: Shimmer(height: 220, radius: 22)),
                      SizedBox(width: 14),
                      Expanded(child: Shimmer(height: 220, radius: 22)),
                    ],
                  ),
                ],
              ),
            ),
          _rail(
            'تشكيلة اليوم المحدودة',
            'فساتين وعبايات واسعة مختارة لليوم، بتتغير بكرة',
            rail((p) => p.rating >= 4.8, 6),
          ),
          _curatedRail(),
          const SizedBox(height: 36),
        ],
      ),
    );
  }
}

Widget sizeGuideTable() {
  const rows = [
    ('S', '86', '68', '94'),
    ('M', '90', '72', '98'),
    ('L', '96', '78', '104'),
    ('XL', '102', '84', '110'),
    ('2XL', '108', '90', '116'),
  ];
  return Table(
    border: TableBorder.all(color: line, borderRadius: BorderRadius.circular(12)),
    children: [
      const TableRow(
        decoration: BoxDecoration(color: Color(0xFFFFE3C2)),
        children: [
          _SizeCell('المقاس', bold: true),
          _SizeCell('الصدر', bold: true),
          _SizeCell('الخصر', bold: true),
          _SizeCell('الورك', bold: true),
        ],
      ),
      for (final r in rows)
        TableRow(children: [
          _SizeCell(r.$1, bold: true), _SizeCell(r.$2), _SizeCell(r.$3), _SizeCell(r.$4),
        ]),
    ],
  );
}

void showSizeGuide(BuildContext context) {
  const rows = [
    ('S', '86', '68', '94'),
    ('M', '90', '72', '98'),
    ('L', '96', '78', '104'),
    ('XL', '102', '84', '110'),
    ('2XL', '108', '90', '116'),
  ];
  showModalBottomSheet(
    context: context,
    backgroundColor: cream,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AnimatedDove(size: 64),
          TrText('دليل مقاسات قُمرية', style: head(22, plum)),
          const SizedBox(height: 6),
          const TrText(
            'المقاسات بالسنتيمتر، ولو محتارة بين مقاسين اختاري الأكبر للراحة',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, height: 1.6),
          ),
          const SizedBox(height: 16),
          sizeGuideTable(),
          const SizedBox(height: 12),
          const TrText(
            'العبايات الواسعة غالباً مقاسها مريح، راجعي طول العباية قبل الطلب',
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ],
      ),
    ),
  );
}

class _SizeCell extends StatelessWidget {
  final String text;
  final bool bold;
  const _SizeCell(this.text, {this.bold = false});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: TrText(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: plum,
        fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      ),
    ),
  );
}

/// Dedupe same image in different size variants (SHEIN CDN serves
/// _thumbnail / _405x552 / query-sized copies of one photo).
String imageIdentityKey(String u) {
  var k = u.split('?').first.toLowerCase();
  k = k.replaceFirst(RegExp(r'^https?://[^/]+'), '');
  k = k.replaceAll(
    RegExp(r'_(thumbnail|square|crop|small|medium|large)[^/]*?(?=\.[a-z]+$)'),
    '',
  );
  k = k.replaceAll(RegExp(r'_\d+x\d+(?=\.[a-z]+$)'), '');
  k = k.replaceAll(RegExp(r'-\d+x\d+(?=\.[a-z]+$)'), '');
  return k;
}

final _colorWords = RegExp(
  r'black|white|grey|gray|silver|gold|beige|brown|tan|khaki|cream|ivory|apricot|pink|rose|red|burgundy|maroon|wine|purple|violet|lilac|lavender|blue|navy|teal|turquoise|green|olive|mint|yellow|mustard|orange|coral|peach|nude|champagne|bronze|copper|multicolor|multi|colorblock|floral|print|stripe|plaid|check|denim|wash|أسود|أبيض|رمادي|فضي|ذهبي|بيج|بني|كريمي|وردي|أحمر|عنابي|خمري|بنفسجي|ليلكي|أزرق|كحلي|أخضر|زيتوني|أصفر|برتقالي|خوخي|مشجر|مخطط',
  caseSensitive: false,
);
bool isColorName(String n) =>
    n.trim().isNotEmpty &&
    n.length <= 40 &&
    !RegExp(
      r'seller|store|shop|brand|shein|club|trend',
      caseSensitive: false,
    ).hasMatch(n) &&
    _colorWords.hasMatch(n);

/// Keep only real colour options: colour-word name + valid swatch image
/// (or no image, shown as palette icon — never an empty/broken swatch).
List<Map<String, String>> sanitizeColorOptions(Iterable<Map> raw) {
  final seen = <String>{};
  final out = <Map<String, String>>[];
  for (final e in raw) {
    final name = '${e['name'] ?? ''}'.trim();
    if (!isColorName(name) || !seen.add(name.toLowerCase())) continue;
    var img = '${e['image'] ?? ''}'.trim();
    if (!img.startsWith('http') ||
        RegExp(
          r'logo|favicon|icon|sprite|avatar|placeholder|blank|banner|promo',
          caseSensitive: false,
        ).hasMatch(img) ||
        !RegExp(
          r'\.(jpe?g|png|webp)(\?|$)',
          caseSensitive: false,
        ).hasMatch(img)) {
      img = '';
    }
    out.add({'name': name, 'image': img});
  }
  return out;
}

bool isPromoImage(String u) => RegExp(
  r'logo|favicon|icon|sprite|avatar|banner|promo|trend|club|campaign|coupon|store|seller|header|footer',
  caseSensitive: false,
).hasMatch(u);

List<String> dedupeImages(List<String> imgs) {
  int score(String u) {
    final m = RegExp(r'(\d{3,4})x(\d{3,4})').firstMatch(u);
    return (m == null ? 900 : int.parse(m.group(1)!)) -
        (RegExp(r'_(thumbnail|square|crop)').hasMatch(u) ? 50 : 0);
  }

  final best = <String, String>{};
  final order = <String>[];
  for (final u in imgs) {
    if (u.isEmpty || isPromoImage(u)) continue;
    final k = imageIdentityKey(u);
    if (!best.containsKey(k)) {
      best[k] = u;
      order.add(k);
    } else if (score(u) > score(best[k]!))
      best[k] = u;
  }
  return [for (final k in order) best[k]!];
}

class FullscreenGallery extends StatefulWidget {
  final List<String> images;
  final int initial;
  const FullscreenGallery({super.key, required this.images, this.initial = 0});
  @override
  State<FullscreenGallery> createState() => _FullscreenGalleryState();
}

class _FullscreenGalleryState extends State<FullscreenGallery> {
  late final _c = PageController(initialPage: widget.initial);
  late int _page = widget.initial;
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final imgs = dedupeImages(widget.images);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _c,
            itemCount: imgs.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: imgs[i].startsWith('http')
                    ? Image.network(
                        imgs[i],
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.image_not_supported_outlined,
                          color: Colors.white54,
                          size: 48,
                        ),
                      )
                    : Image.asset(imgs[i], fit: BoxFit.contain),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            right: 16,
            left: 16,
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                  style: IconButton.styleFrom(backgroundColor: Colors.black45),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: TrText(
                    '${_page + 1} / ${imgs.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
  Map<String, String>? selectedColor;
  late String size = widget.product.sizes.contains('M')
      ? 'M'
      : widget.product.sizes.first;
  int qty = 1, page = 0;
  final galleryC = PageController();

  List<Product> get gallery {
    final p = widget.product;
    if (p.networkImage) {
      final imgs = dedupeImages(
        p.images.isEmpty ? [p.image] : [p.image, ...p.images],
      );
      return [
        for (final im in imgs)
          Product(
            p.id,
            p.name,
            p.desc,
            im,
            p.priceSar,
            sizes: p.sizes,
            colors: p.colors,
            images: p.images,
          ),
      ];
    }
    final same = catalogue
        .where((e) => e.category == p.category && e.id != p.id)
        .take(3)
        .toList();
    return [p, ...same];
  }

  @override
  void dispose() {
    galleryC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final fav = store.favourites.contains(p.id);
    final related = catalogue
        .where((e) => e.category == p.category && e.id != p.id)
        .take(6)
        .toList();
    return Scaffold(
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.only(bottom: 118),
            children: [
              Stack(
                children: [
                  SizedBox(
                    height: 500,
                    child: PageView.builder(
                      controller: galleryC,
                      itemCount: gallery.length,
                      onPageChanged: (i) => setState(() => page = i),
                      itemBuilder: (_, i) => GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => FullscreenGallery(
                              images: [for (final g in gallery) g.image],
                              initial: i,
                            ),
                          ),
                        ),
                        child: i == 0
                            ? Hero(
                                tag: 'img-${p.id}',
                                child: productImage(
                                  gallery[i],
                                  height: 500,
                                  width: double.infinity,
                                ),
                              )
                            : productImage(
                                gallery[i],
                                height: 500,
                                width: double.infinity,
                              ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0, 0.25, 0.8, 1],
                            colors: [
                              Colors.black.withValues(alpha: 0.28),
                              Colors.transparent,
                              Colors.transparent,
                              cream.withValues(alpha: 0.9),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 10,
                    right: 16,
                    left: 16,
                    child: Row(
                      children: [
                        _circleBtnWidget(
                          backArrowIcon(),
                          () => Navigator.pop(context),
                        ),
                        const Spacer(),
                        _circleBtn(
                          fav ? Icons.favorite : Icons.favorite_border,
                          () async {
                            await store.toggleFavourite(p);
                            setState(() {});
                          },
                          color: terracotta,
                        ),
                      ],
                    ),
                  ),
                  if (p.discountPct > 0)
                    Positioned(
                      bottom: 26,
                      right: 18,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          gradient: goldGradient,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: TrText(
                          '-${p.discountPct}% اليوم',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 30,
                    left: 18,
                    child: Row(
                      children: [
                        for (var i = 0; i < gallery.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: page == i ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: page == i ? plum : const Color(0xFFD8BFAE),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RiseIn(
                      child: TrText(
                        p.name,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var i = 0; i < 5; i++)
                          Icon(
                            Icons.star_rounded,
                            size: 20,
                            color: i < p.rating.round() ? gold : line,
                          ),
                        TrText(
                          '  ${p.rating}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TrText(
                          '  (${p.reviews} تقييم)',
                          style: const TextStyle(color: muted),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: soft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: TrText(
                            p.category,
                            style: const TextStyle(
                              color: plum,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        TrText(
                          '${fmtSar(p.priceSar)} SAR',
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: plum,
                          ),
                        ),
                        if (p.oldPriceSar != null) ...[
                          const SizedBox(width: 10),
                          TrText(
                            '${fmtSar(p.oldPriceSar!)} SAR',
                            style: const TextStyle(
                              fontSize: 17,
                              color: muted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFB3261E),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: TrText(
                              '-${p.discountPct}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    TrText(
                      p.desc,
                      style: const TextStyle(
                        color: muted,
                        height: 1.75,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (p.colorOptions.isNotEmpty) ...[
                      Row(
                        children: [
                          TrText('اللون', style: head(21, plum)),
                          const SizedBox(width: 8),
                          if (selectedColor != null)
                            TrText(
                              selectedColor!['name']!,
                              style: const TextStyle(
                                color: muted,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          else
                            const TrText(
                              'اختاري اللون أولاً',
                              style: TextStyle(
                                color: terracotta,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final c in p.colorOptions)
                            Pressable(
                              onTap: () => setState(() => selectedColor = c),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 240),
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: selectedColor == c ? plum : line,
                                        width: selectedColor == c ? 2.6 : 1,
                                      ),
                                      boxShadow: selectedColor == c
                                          ? const [
                                              BoxShadow(
                                                color: Color(0x335C2440),
                                                blurRadius: 12,
                                                offset: Offset(0, 5),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: (c['image'] ?? '').isNotEmpty
                                          ? Image.network(
                                              c['image']!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  const Icon(
                                                    Icons.palette_outlined,
                                                    color: plum,
                                                  ),
                                            )
                                          : const Icon(
                                              Icons.palette_outlined,
                                              color: plum,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  SizedBox(
                                    width: 64,
                                    child: TrText(
                                      c['name']!,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: selectedColor == c
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                        color: selectedColor == c
                                            ? plum
                                            : muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 22),
                    ],
                    Row(
                      children: [
                        TrText('المقاس', style: head(21, plum)),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => showSizeGuide(context),
                          icon: const Icon(Icons.straighten_rounded, size: 18),
                          label: const TrText('دليل المقاسات'),
                          style: TextButton.styleFrom(foregroundColor: plum),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final s in p.sizes)
                          Pressable(
                            onTap: () => setState(() => size = s),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              width: 58,
                              height: 52,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: size == s ? plumGradient : null,
                                color: size == s ? null : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: size == s ? plum : line,
                                ),
                                boxShadow: size == s
                                    ? const [
                                        BoxShadow(
                                          color: Color(0x335C2440),
                                          blurRadius: 14,
                                          offset: Offset(0, 6),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: AnimatedScale(
                                scale: size == s ? 1.12 : 1,
                                duration: const Duration(milliseconds: 240),
                                curve: Curves.elasticOut,
                                child: TrText(
                                  s,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    color: size == s ? Colors.white : ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        TrText('الكمية', style: head(21, plum)),
                        const Spacer(),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: line),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.remove_rounded,
                                  color: plum,
                                ),
                                onPressed: qty > 1
                                    ? () => setState(() => qty--)
                                    : null,
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                transitionBuilder: (c, a) =>
                                    ScaleTransition(scale: a, child: c),
                                child: TrText(
                                  '$qty',
                                  key: ValueKey(qty),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.add_rounded,
                                  color: plum,
                                ),
                                onPressed: () => setState(() => qty++),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: line),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.local_shipping_rounded, color: plum),
                          SizedBox(width: 12),
                          Expanded(
                            child: TrText(
                              'التوصيل خلال 10 إلى 15 يوماً، والسعر النهائي ثابت من لحظة الدفع',
                              style: TextStyle(height: 1.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (related.isNotEmpty) ...[
                sectionTitle('قطع تشبهها', sub: 'ممكن تعجبك كمان'),
                SizedBox(
                  height: 292,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: related.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, i) =>
                        RiseIn(index: i, child: ProductCard(related[i])),
                  ),
                ),
              ],
            ],
          ),
          // Sticky buy bar
          Positioned(
            right: 0,
            left: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(context).padding.bottom + 14,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x245C2440),
                    blurRadius: 26,
                    offset: Offset(0, -8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const TrText('المجموع', style: TextStyle(color: muted)),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        child: TrText(
                          '${fmtSar(p.priceSar * qty)} SAR',
                          key: ValueKey(qty),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: plum,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: GradientButton(
                      'أضيفي للسلة',
                      icon: Icons.shopping_bag_rounded,
                      onTap: () {
                        if (p.colorOptions.isNotEmpty &&
                            selectedColor == null) {
                          snack(
                            context,
                            'اختاري اللون أولاً قبل الإضافة للسلة',
                          );
                          return;
                        }
                        for (var i = 0; i < qty; i++) {
                          store.addToCart(
                            p,
                            size,
                            color: selectedColor?['name'] ?? '',
                            colorImage: selectedColor?['image'] ?? '',
                          );
                        }
                        snackCart(
                          context,
                          selectedColor == null ? 'أُضيفت إلى سلتك، مقاس $size' : 'أُضيفت إلى سلتك، مقاس $size، اللون ${selectedColor!['name']}',
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleBtnWidget(Widget icon, VoidCallback onTap) => Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: const BoxDecoration(
            color: Color(0xE6FFFFFF),
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: icon,
        ),
      );

  Widget _circleBtn(IconData icon, VoidCallback onTap, {Color color = plum}) =>
      Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: const BoxDecoration(
            color: Color(0xE6FFFFFF),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x1F000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: color, size: 21),
        ),
      );
}

class CartPage extends StatefulWidget {
  const CartPage({super.key});
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => store.applyBestCoupon());
  }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, _) => Scaffold(
        appBar: AppBar(title: TrText('سلة التسوق', style: head(24, plum))),
        body: store.cart.isEmpty
            ? emptyState(
                Icons.shopping_bag_outlined,
                'سلتك فارغة',
                'اختاري قطعة تعجبك من الرئيسية، وحتلقيها هنا',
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
                                  width: 76,
                                  height: 96,
                                  fit: BoxFit.cover,
                                )
                              : Image.asset(
                                  store.cart[i]['image'],
                                  width: 76,
                                  height: 96,
                                  fit: BoxFit.cover,
                                ),
                        ),
                        title: TrText(
                          '${productTitle('${store.cart[i]['name']}')}، مقاس ${store.cart[i]['size']}${'${store.cart[i]['color'] ?? ''}'.isNotEmpty ? '، اللون ${store.cart[i]['color']}' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Row(
                          children: [
                            TrText('${fmtSar(store.cart[i]['priceSar'] as num)} SAR'),
                            const SizedBox(width: 10),
                            Pressable(
                              onTap: () {
                                final q = store.cart[i]['qty'] as int;
                                if (q > 1) store.cart[i]['qty'] = q - 1;
                                if (store.enforceCouponForCart()) {
                                  snack(
                                    context,
                                    'انسحب الكوبون لأن سلتك نزلت عن شرطه',
                                  );
                                }
                                store.save();
                              },
                              child: const Icon(
                                Icons.remove_circle_outline,
                                color: plum,
                                size: 21,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                              ),
                              child: TrText(
                                '${store.cart[i]['qty']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Pressable(
                              onTap: () {
                                store.cart[i]['qty'] =
                                    (store.cart[i]['qty'] as int) + 1;
                                store.save();
                              },
                              child: const Icon(
                                Icons.add_circle_outline,
                                color: plum,
                                size: 21,
                              ),
                            ),
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: terracotta,
                          ),
                          onPressed: () {
                            store.cart.removeAt(i);
                            if (store.enforceCouponForCart()) {
                              snack(
                                context,
                                'انسحب الكوبون لأن سلتك نزلت عن شرطه',
                              );
                            }
                            store.save();
                          },
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Pressable(
                    onTap: () async {
                      final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const CouponsPage(pickMode: true)));
                      if (code != null && context.mounted) snack(context, 'طُبّق كوبون $code على سلتك');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                      child: Row(children: [
                        const Icon(Icons.local_offer_outlined, color: plum, size: 20),
                        const SizedBox(width: 10),
                        Expanded(child: TrText(store.coupon == null ? 'اختاري كوبون من كوبوناتي' : 'الكوبون المطبق: ${store.coupon} — اضغطي للتبديل', style: const TextStyle(fontWeight: FontWeight.w700, color: plum))),
                        Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left, color: muted),
                      ]),
                    ),
                  ),
                  if (store.coupon != null && store.coupon!.startsWith('GAME') && store.gameCouponExpiresAt != null) ...[
                    const SizedBox(height: 12),
                    Center(child: GameCountdown(expiresAt: store.gameCouponExpiresAt!)),
                  ],
                  const SizedBox(height: 18),
                  _row('قيمة القطع', '${fmtSar(store.cartSar)} SAR'),
                  _row('الشحن والتوصيل', '${fmtSar(store.shipSar)} SAR'),
                  _row('رسوم الخدمة', '${fmtSar(store.serviceSar)} SAR'),
                  if (store.coupon != null)
                    Row(
                      children: [
                        Expanded(
                          child: TrText(
                            'الكوبون المطبق: ${store.coupon}',
                            style: const TextStyle(
                              color: terracotta,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            store.coupon = null;
                            store.save();
                          },
                          child: const TrText('إزالة'),
                        ),
                      ],
                    ),
                  if (store.discountSar > 0)
                    _row(
                      'خصم الكوبون',
                      '- ${fmtSar(store.discountSar)} SAR',
                      color: terracotta,
                    ),
                  const Divider(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const TrText(
                        'المبلغ المستحق',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TrText(
                        '${fmtSar(store.totalSar)} SAR\n${fmt(store.totalSdg)} SDG',
                        textAlign: TextAlign.left,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          color: plum,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const TrText(
                    'سعر نهائي ثابت، لا يتغير بعد الدفع',
                    style: TextStyle(color: muted),
                  ),
                  TrText(
                    'بتكسبي 100 نقطة بعد تأكيد دفع الطلب',
                    style: const TextStyle(
                      color: terracotta,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 20),
                  GradientButton(
                    'إتمام الطلب والدفع ببنكك',
                    icon: Icons.lock_rounded,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PaymentPage()),
                    ),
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
        TrText(a, style: const TextStyle(color: muted, fontSize: 16)),
        TrText(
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
  Map<String, dynamic>? ocr;
  bool readingNotice = false;
  int _noticeToken = 0;

  void _deleteNotice() {
    _noticeToken++;
    final old = notice;
    setState(() {
      notice = null;
      ocr = null;
      readingNotice = false;
    });
    if (old != null) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
    snack(context, 'حذفنا الإشعار، ارفعي إشعار التحويل الصحيح');
  }

  Future<void> _pickNotice() async {
    // Each stage isolated: picker, validation, copy, OCR.
    // Nothing here may exit the app; every failure is Arabic.
    XFile? f;
    try {
      f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 75,
        requestFullMetadata: false,
      );
    } catch (_) {
      if (mounted) {
        snack(
          context,
          'ما قدرنا نفتح الصور، تأكدي من إذن الصور وجرّبي مرة أخرى',
        );
      }
      return;
    }
    if (f == null || !mounted) return;
    String savedPath;
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length < 1024) {
        if (mounted) snack(context, 'الصورة دي فاضية، اختاري صورة الإشعار');
        return;
      }
      if (bytes.length > 8 * 1024 * 1024) {
        if (mounted) {
          snack(context, 'الصورة كبيرة شديد، اختاري لقطة شاشة للإشعار');
        }
        return;
      }
      final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final isWebp =
          bytes.length > 12 &&
          String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
      if (!isJpeg && !isPng && !isWebp) {
        if (mounted) {
          snack(
            context,
            'صيغة الصورة دي ما مدعومة، خدي لقطة شاشة للإشعار وارفعيها',
          );
        }
        return;
      }
      final ext = isPng
          ? 'png'
          : isWebp
          ? 'webp'
          : 'jpg';
      final out = File(
        '${Directory.systemTemp.path}/gomriya_notice_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await out.writeAsBytes(bytes, flush: true);
      savedPath = out.path;
    } catch (_) {
      if (mounted) {
        snack(context, 'ما قدرنا نجهّز الصورة، جرّبي صورة تانية');
      }
      return;
    }
    if (!mounted) return;
    final old = notice;
    final token = ++_noticeToken;
    setState(() {
      notice = savedPath;
      readingNotice = true;
      ocr = null;
    });
    if (old != null && old != savedPath) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
    try {
      final r = await readBankakNotice(savedPath)
          .timeout(const Duration(seconds: 20));
      if (mounted && token == _noticeToken) {
        setState(() => ocr = r);
      }
    } catch (_) {
      if (mounted && token == _noticeToken) {
        snack(
          context,
          'ما قدرنا نقرأ الإشعار تلقائياً، لكن الصورة جاهزة وبنراجعها',
        );
      }
    } finally {
      if (mounted && token == _noticeToken) {
        setState(() => readingNotice = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: TrText('الدفع ببنكك', style: head(24, plum))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: plumGradient,
              borderRadius: BorderRadius.circular(26),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x405C2440),
                  blurRadius: 22,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  left: -30,
                  top: -40,
                  child: Container(
                    width: 130,
                    height: 130,
                    decoration: const BoxDecoration(
                      color: Color(0x1FFFE1BE),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  left: 46,
                  bottom: -56,
                  child: Container(
                    width: 110,
                    height: 84,
                    decoration: const BoxDecoration(
                      color: Color(0x14FFFFFF),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const TrText(
                        'المبلغ المستحق',
                        style: TextStyle(
                          color: Color(0xFFFFE9D6),
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TrText(
                        '${fmtSar(store.totalSar)} SAR = ${fmt(store.totalSdg)} SDG',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const TrText(
                        'حوّلي إلى حساب قُمرية في بنك الخرطوم',
                        style: TextStyle(color: Color(0xFFF3D9E4)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _step(1, 'حوّلي المبلغ', 'من تطبيق بنكك إلى حساب قُمرية'),
          _step(2, 'ارفعي إشعار التحويل', 'صورة واضحة للمبلغ ورقم العملية'),
          _step(3, 'استلمي تأكيد الطلب', 'بنرسل ليك رقم الطلب وموعد التوصيل'),
          const SizedBox(height: 16),
          if (notice == null)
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
              label: const TrText('رفع إشعار التحويل'),
              onPressed: busy ? null : _pickNotice,
            ),
          if (notice != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(
                File(notice!),
                height: 180,
                fit: BoxFit.cover,
                cacheWidth: 900,
                errorBuilder: (_, _, _) => Container(
                  height: 120,
                  color: soft,
                  alignment: Alignment.center,
                  child: const TrText(
                    'تم اختيار الإشعار',
                    style: TextStyle(color: plum, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : _pickNotice,
                    icon: const Icon(Icons.swap_horiz),
                    label: const TrText('استبدال الإشعار'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: plum,
                      side: const BorderSide(color: plum),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : _deleteNotice,
                    icon: const Icon(Icons.delete_outline),
                    label: const TrText('حذف الإشعار'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFB3261E),
                      side: const BorderSide(color: Color(0xFFB3261E)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (readingNotice) ...[
            const SizedBox(height: 14),
            const Center(child: AnimatedDove(size: 72, flying: true)),
            const TrText(
              'بنقرأ إشعار التحويل...',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted),
            ),
          ],
          if (ocr != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TrText('تم تحميل الصورة', style: head(19, plum)),
                  const SizedBox(height: 8),
                  TrText(
                    'المبلغ: ${ocr!['bankak_amount'] == null ? 'غير واضح' : '${fmt(ocr!['bankak_amount'] as num)} SDG'}',
                  ),
                  TrText(
                    'رقم العملية: ${'${ocr!['bankak_trx_id']}'.isEmpty ? 'غير واضح' : ocr!['bankak_trx_id']}',
                  ),
                  if ('${ocr!['bankak_to_name']}'.isNotEmpty)
                    TrText('المستفيد: ${ocr!['bankak_to_name']}'),
                  if (ocr!['bankak_amount'] != null &&
                      ((ocr!['bankak_amount'] as num) - store.totalSdg).abs() >
                          1) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFBE7E7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TrText(
                        'انتبهي: مبلغ الإشعار مختلف عن المبلغ المستحق ${fmt(store.totalSdg)} SDG. تأكدي قبل تأكيد الطلب.',
                        style: const TextStyle(
                          color: Color(0xFFB3261E),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          AnimatedBuilder(
            animation: store,
            builder: (_, _) {
              final missing = store.missingCheckout;
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: missing.isEmpty
                      ? const Color(0xFFE7F4EA)
                      : const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TrText(
                      missing.isEmpty
                          ? 'عنوانك ورقمك كاملين'
                          : 'قبل تأكيد الطلب كمّلي بيانات التوصيل',
                      style: head(18, plum),
                    ),
                    const SizedBox(height: 6),
                    TrText(
                      missing.isEmpty
                          ? '${store.composedAddress}\n${store.phone}'
                          : 'الناقص: ${missing.map(tr).join('، ')}',
                      style: const TextStyle(height: 1.7),
                    ),
                    if (missing.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          if (store.validPhone) {
                            await _editAddress(context);
                          } else if (store.city.isNotEmpty &&
                              store.district.isNotEmpty) {
                            await _editProfile(context);
                          } else {
                            await _editAddress(context);
                            if (context.mounted && !store.validPhone) {
                              await _editProfile(context);
                            }
                          }
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(Icons.edit_location_alt_outlined),
                        label: const TrText('كمّلي بيانات التوصيل'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: plum,
                          side: const BorderSide(color: plum),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          GradientButton(
            'تأكيد الطلب',
            icon: Icons.check_circle_rounded,
            busy: busy,
            onTap: () async {
              if (store.missingCheckout.isNotEmpty) {
                snack(
                  context,
                  'كمّلي بيانات التوصيل أولاً: ${store.missingCheckout.map(tr).join('، ')}',
                );
                return;
              }
              if (notice == null) {
                snack(context, 'ارفعي إشعار التحويل أولاً');
                return;
              }
              setState(() => busy = true);
              Map<String, dynamic> order;
              try {
                order = await store.placeOrder(notice, ocr);
              } catch (_) {
                if (mounted) {
                  setState(() => busy = false);
                  snack(context, 'حصلت مشكلة في إرسال الطلب، جرّبي مرة أخرى');
                }
                return;
              }
              if (!context.mounted) return;
              if (order['syncPending'] == true && order['remoteId'] == null) {
                snack(
                  context,
                  'طلبك محفوظ عندك ولسه ما وصلنا، افتحي التطبيق بعد شوية وحنرسله تلقائياً',
                );
              } else
              if (order['noticeUploadFailed'] == true) {
                snack(
                  context,
                  'طلبك اتسجل، لكن صورة الإشعار ما وصلتنا، بنكلمك نطلبها منك',
                );
              }
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const Shell()),
              );
              snack(
                context,
                'استلمنا طلبك رقم ${order['no']}، بنأكد الدفع ونبدأ تجهيزه',
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _step(int n, String t, String s) => RiseIn(
    index: n,
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0FB06242),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              gradient: goldGradient,
              shape: BoxShape.circle,
            ),
            child: TrText(
              '$n',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TrText(
                  t,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                TrText(s, style: const TextStyle(color: muted)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class OrderDetailPage extends StatelessWidget {
  final Map<String, dynamic> order;
  const OrderDetailPage({super.key, required this.order});
  @override
  Widget build(BuildContext context) {
    final items = parseOrderItems(order);
    return Scaffold(
      appBar: AppBar(
        title: TrText('طلب رقم ${order['no']}', style: head(24, plum)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TrText(
            '${order['status']}',
            style: const TextStyle(
              color: gold,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          TrText(
            'المجموع: ${fmt((order['totalSdg'] as num?) ?? 0)} SDG',
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 18),
          if (items.isEmpty)
            const TrText(
              'تفاصيل القطع بتظهر هنا بعد تأكيد الطلب',
              style: TextStyle(color: muted, height: 1.7),
            ),
          for (final it in items) ...[
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: const BorderSide(color: line),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Builder(
                      builder: (_) {
                        final imgs = ((it['images'] as List?) ?? const [])
                            .map((e) => '$e')
                            .where((e) => e.startsWith('http'))
                            .toList();
                        final all = imgs.isNotEmpty
                            ? imgs
                            : ['${it['image'] ?? ''}'];
                        return SizedBox(
                          height: 260,
                          child: PageView.builder(
                            itemCount: all.length,
                            itemBuilder: (_, i) => ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: all[i].startsWith('http')
                                  ? Image.network(all[i], fit: BoxFit.cover)
                                  : all[i].startsWith('assets/')
                                  ? Image.asset(all[i], fit: BoxFit.cover)
                                  : Container(
                                      color: soft,
                                      child: const Icon(
                                        Icons.shopping_bag_outlined,
                                        color: muted,
                                        size: 44,
                                      ),
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    TrText(productTitle('${it['name']}'), style: head(19, plum)),
                    const SizedBox(height: 6),
                    TrText(
                      'المقاس ${it['size']}${'${it['color'] ?? ''}'.isNotEmpty ? ' · اللون ${it['color']}' : ''} · العدد ${it['qty']} · ${fmt((it['priceSar'] as num?) ?? 0)} SAR',
                      style: const TextStyle(color: muted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if ('${order['deliveryAddress'] ?? ''}'.isNotEmpty) ...[
            TrText('عنوان التوصيل', style: head(20, plum)),
            const SizedBox(height: 6),
            TrText(
              '${order['deliveryAddress']}\n${order['phone'] ?? ''}',
              style: const TextStyle(color: muted, height: 1.7),
            ),
            const SizedBox(height: 14),
          ],
          TrText('تتبع الطلب', style: head(20, plum)),
          const SizedBox(height: 10),
          for (var i = 0; i < _OrdersPageState.stages.length; i++)
            ListTile(
              leading: Icon(
                i < ((order['stage'] as int?) ?? 0)
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: i < ((order['stage'] as int?) ?? 0) ? gold : muted,
              ),
              title: TrText(_OrdersPageState.stages[i].$1),
              subtitle: TrText(_OrdersPageState.stages[i].$2),
            ),
        ],
      ),
    );
  }
}

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => store.syncOrders());
  }

  static const stages = [
    ('تم تأكيد الدفع', 'استلمنا دفعك وبدأنا تجهيز طلبك'),
    ('تم تأكيد الطلب', 'ثبّتنا قطعتك بمقاسها ولونها'),
    ('وصل مستودع قمرية في بلد الشحن', 'استلمنا طردك وراجعناه ووزنّاه'),
    ('غادر مستودع قمرية في بلد الشحن', 'شحنتك بدأت رحلتها إلى السودان'),
    ('وصل مستودع قمرية في السودان', 'بنكلمك لما شحنتك توصل، وبنرتّبها للتوصيل'),
    ('وصل مكتب قمرية أم درمان', 'طلبك قريب منك، بنجهّزه ليك'),
    ('خرج للتوصيل', 'مندوبنا في الطريق وحيتواصل معاك قبل الوصول'),
    ('تم التسليم', 'وصلتك قطعتك، بالعافية عليك'),
  ];
  List<Widget> _historyFor(Map<String, dynamic> o, int i) {
    final hist = (o['history'] as List?) ?? [];
    for (final h in hist) {
      if (h is Map && h['stage'] == i + 1) {
        final date = '${h['at'] ?? ''}';
        final note = '${h['note'] ?? ''}';
        return [
          if (date.isNotEmpty)
            TrText(
              date.split('T').first,
              style: const TextStyle(
                color: gold,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (note.isNotEmpty)
            TrText(note, style: const TextStyle(color: muted, fontSize: 13)),
        ];
      }
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, _) => Scaffold(
        appBar: AppBar(title: TrText('طلباتي', style: head(26, plum))),
        body: RefreshIndicator(
          color: plum,
          onRefresh: store.syncOrders,
          child: store.orders.isEmpty
              ? ListView(
                  children: [
                    SizedBox(height: 180),
                    emptyState(
                      Icons.receipt_long_outlined,
                      'لا توجد طلبات بعد',
                      'أول طلب ليك حيظهر هنا، وتتابعي رحلته خطوة بخطوة',
                    ),
                  ],
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    for (final o in store.orders) ...[
                      Card(
                        elevation: 0,
                        color: Colors.white,
                        margin: const EdgeInsets.only(bottom: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                          side: const BorderSide(color: line),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TrText(
                                      'طلب رقم ${o['no']}',
                                      style: head(19, plum),
                                    ),
                                  ),
                                  TrText(
                                    '${o['status']}',
                                    style: const TextStyle(
                                      color: gold,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              for (final it in parseOrderItems(o))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          12,
                                        ),
                                        child: SizedBox(
                                          width: 62,
                                          height: 76,
                                          child:
                                              '${it['image'] ?? ''}'
                                                  .startsWith('http')
                                              ? Image.network(
                                                  '${it['image']}',
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) =>
                                                      Container(color: soft),
                                                )
                                              : '${it['image'] ?? ''}'
                                                    .startsWith('assets/')
                                              ? Image.asset(
                                                  '${it['image']}',
                                                  fit: BoxFit.cover,
                                                )
                                              : Container(
                                                  color: soft,
                                                  child: const Icon(
                                                    Icons
                                                        .shopping_bag_outlined,
                                                    color: muted,
                                                  ),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            TrText(
                                              productTitle('${it['name'] ?? ''}'),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                height: 1.4,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            TrText(
                                              [
                                                if ('${it['size'] ?? ''}'
                                                    .trim()
                                                    .isNotEmpty)
                                                  'المقاس ${it['size']}',
                                                if ('${it['color'] ?? ''}'
                                                    .trim()
                                                    .isNotEmpty)
                                                  'اللون ${it['color']}',
                                                'العدد ${it['qty'] ?? 1}',
                                                if (((it['priceSar'] as num?) ??
                                                        0) >
                                                    0)
                                                  '${fmt((it['priceSar'] as num))} SAR',
                                              ].join(' · '),
                                              style: const TextStyle(
                                                color: muted,
                                                height: 1.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const Divider(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: TrText(
                                      'المجموع ${fmt((o['totalSdg'] as num?) ?? 0)} SDG',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: plum,
                                      ),
                                    ),
                                  ),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: plum,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          14,
                                        ),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.local_shipping_outlined,
                                      size: 19,
                                    ),
                                    label: const TrText('تتبع الطلب'),
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            OrderDetailPage(order: o),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (o['paymentStatus'] == 'approved') ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE3F2E8),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.verified_rounded,
                                        color: Color(0xFF1E7B45),
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: TrText(
                                          'تم تأكيد دفعك، طلبك بدأ التجهيز',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF1E7B45),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (o['paymentStatus'] == 'rejected') ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFBE7E7),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.error_outline_rounded,
                                        color: Color(0xFFB3261E),
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: TrText(
                                          'لم يتم تأكيد الدفع، تواصلي مع الدعم الفني',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFFB3261E),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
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
                      label: const TrText('الدعم الفني'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SupportPage()),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

const tierGradients = [
  LinearGradient(colors: [Color(0xFF8A5A3B), Color(0xFFB07B4F)]),
  LinearGradient(colors: [Color(0xFF6E7B8B), Color(0xFF9AA7B5)]),
  LinearGradient(colors: [Color(0xFF9A6B14), Color(0xFFD9A83C)]),
  LinearGradient(colors: [Color(0xFF5C2440), Color(0xFF8E2A6B), Color(0xFFC4964A)]),
];
const tierIcons = [Icons.eco_rounded, Icons.water_drop_rounded, Icons.star_rounded, Icons.workspace_premium_rounded];

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (_, _) {
        final tier = store.tier; // single source for header + card
        return Scaffold(
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              Container(
                decoration: const BoxDecoration(gradient: plumGradient),
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.of(context).padding.top + 20,
                  20,
                  54,
                ),
                child: Row(
                  children: [
                    Image.asset(
                      'assets/images/logo-transparent.png',
                      height: 74,
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TrText(
                          store.name.isEmpty ? 'عميلة قُمرية' : store.name,
                          style: head(24, Colors.white),
                        ),
                        TrText(
                          'عضوة قُمرية ${tier.name}',
                          style: const TextStyle(color: Color(0xFFFFE1BE)),
                        ),
                        TrText(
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
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: tierGradients[tier.index],
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: const [
                        BoxShadow(color: Color(0x335B1F4E), blurRadius: 24, offset: Offset(0, 12)),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFFE3B86B), size: 24),
                            const SizedBox(width: 10),
                            TrText('محفظتي', style: head(20, Colors.white)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0x33FFFFFF),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(tierIcons[tier.index], color: const Color(0xFFFFE1BE), size: 15),
                                const SizedBox(width: 5),
                                TrText('عضويتك ${tier.name}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                              ]),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(child: _walletStat('${fmt(store.points)}', 'نقاطي')),
                            Expanded(
                              child: FutureBuilder<List<Map<String, dynamic>>>(
                                future: store.fetchCoupons(),
                                builder: (_, snap) {
                                  final rows = snap.data ?? const [];
                                  final active = CouponRules.usableCount(rows, tierIndex: store.tierIndex);
                                  return _walletStat('$active', 'كوبوناتي');
                                },
                              ),
                            ),
                            Expanded(child: _walletStat('${store.qualifyingOrders}', 'طلبات مؤكدة')),
                          ],
                        ),
                        const SizedBox(height: 20),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: tier.progress,
                            minHeight: 8,
                            backgroundColor: const Color(0x33FFFFFF),
                            color: const Color(0xFFE3B86B),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TrText(
                          tier.isTop
                              ? 'وصلتي أعلى عضوية في قُمرية'
                              : 'باقي ليك ${tier.ordersToNext} طلبات مؤكدة لعضوية ${tier.nextName}',
                          style: const TextStyle(color: Color(0xFFFFE9D6), fontSize: 13),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            _smallAction(Icons.workspace_premium_rounded, 'استعملي كوبون العضوية', () async {
                              final err = await store.claimTierCoupon();
                              if (context.mounted) snack(context, err ?? 'طُبّق كوبون عضويتك على سلتك');
                            }),
                            const SizedBox(width: 10),
                            _smallAction(Icons.stars_rounded, 'شوفي مسار عضويتي', () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const PointsPage()));
                            }),
                          ],
                        ),
                      ],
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
                      store.dateOfBirth == null
                          ? '${store.name}، ${store.phone} — أضيفي تاريخ ميلادك'
                          : '${store.name}، ${store.phone}، ميلادك ${_dobLabel(store.dateOfBirth)}',
                      () => _editProfile(context),
                    ),
                    _tile(
                      context,
                      Icons.location_on_outlined,
                      'عناويني',
                      store.address.isEmpty
                          ? 'أضيفي عنوان التوصيل'
                          : '${store.city}، ${store.address}',
                      () => _editAddress(context),
                    ),
                    _tile(
                      context,
                      Icons.straighten,
                      'مقاساتي',
                      'عباية ${store.sizes['عباية']}، فستان ${store.sizes['فستان']}، حذاء ${store.sizes['حذاء']} — ومعاها دليل القياس',
                      () => _editSizes(context),
                    ),
                    _tile(
                      context,
                      Icons.stars_outlined,
                      'مسار عضويتي',
                      'عضويتك الحالية، الباقي ليك، والمزايا',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PointsPage()),
                      ),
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
                      Icons.card_giftcard_outlined,
                      'دعوة صديقاتك',
                      'كودك الخاص: صديقتك تاخد خصم 10% وإنتي 100 نقطة بعد أول طلب مؤكد ليها',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ReferralPage(),
                        ),
                      ),
                    ),
                    _tile(
                      context,
                      Icons.favorite_border,
                      'المفضلة',
                      '${store.favourites.length} قطعة محفوظة',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const FavouritesPage(),
                        ),
                      ),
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
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SupportPage()),
                      ),
                    ),
                    _tile(
                      context,
                      Icons.notifications_outlined,
                      'إشعاراتي',
                      'آخر تحديثات طلباتك',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsPage(),
                        ),
                      ),
                    ),
                    _tile(
                      context,
                      Icons.language_rounded,
                      'اللغة / Language',
                      isEnglish ? 'English' : 'العربية',
                      () => store.setLanguage(isEnglish ? 'ar' : 'en'),
                    ),
                    _tile(
                      context,
                      Icons.play_circle_outline_rounded,
                      'اتعلمي قُمرية',
                      'فيديو قصير: الجلب والشراء والتتبع والكوبونات والعضويات',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LearnGomriyaPage()),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TrText('سياسات قُمرية', style: head(21, plum)),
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
                          MaterialPageRoute(
                            builder: (_) => PolicyPage(doc: doc),
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        foregroundColor: terracotta,
                        side: const BorderSide(color: line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(Icons.logout),
                      label: const TrText('تسجيل الخروج'),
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
        );
      },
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
      TrText(
        v,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: plum,
        ),
      ),
      TrText(l, style: const TextStyle(color: muted)),
    ],
  );

  Widget _walletStat(String v, String l) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TrText(v, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Colors.white)),
      const SizedBox(height: 2),
      TrText(l, style: const TextStyle(color: Color(0xFFF0DCE8), fontSize: 13)),
    ],
  );

  Widget _smallAction(IconData icon, String label, VoidCallback onTap) => Expanded(
    child: Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: plum, size: 17),
            const SizedBox(width: 6),
            Flexible(
              child: TrText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: plum, fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tile(
    BuildContext c,
    IconData icon,
    String t,
    String s,
    VoidCallback? onTap,
  ) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: const BoxDecoration(color: soft, shape: BoxShape.circle),
        child: Icon(icon, color: plum, size: 21),
      ),
      title: TrText(t, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: s.isEmpty ? null : TrText(s),
      trailing: onTap == null
          ? null
          : Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left, color: muted),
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
        labelText: tr(label),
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
                TrText('تغيير كلمة السر', style: head(27, plum)),
                const SizedBox(height: 6),
                const TrText(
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
                GradientButton(
                  'حفظ كلمة السر الجديدة',
                  icon: Icons.lock_rounded,
                  busy: busy,
                  onTap: submit,
                ),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const TrText(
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

bool _isFullName(String s) =>
    s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length >= 2;
String _normalizeName(String s) =>
    s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
const _fullNameError =
    'الاسم الواحد ما بكفي، اكتبي الاسم الأول والأخير، مثال: فريدة يوسف';

Future<void> _editSheet(
  BuildContext context,
  String title,
  List<Widget> fields,
  VoidCallback onSave, {
  String? Function()? validate,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: cream,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        22,
        22,
        MediaQuery.of(ctx).viewInsets.bottom + 26,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AnimatedDove(size: 44),
              const SizedBox(width: 10),
              TrText(title, style: head(24, plum)),
            ],
          ),
          const SizedBox(height: 18),
          ...fields,
          const SizedBox(height: 20),
          GradientButton(
            'حفظ',
            icon: Icons.check_rounded,
            onTap: () async {
              final err = validate?.call();
              if (err != null) {
                snack(ctx, err);
                return;
              }
              onSave();
              await store.syncProfile();
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) snack(context, 'اتحفظت بياناتك');
            },
          ),
        ],
      ),
    ),
  );
}

Widget _editField(
  TextEditingController c,
  String label,
  IconData icon, {
  String? hint,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: TextField(
    controller: c,
    decoration: InputDecoration(
      labelText: tr(label),
      hintText: hint == null ? null : tr(hint),
      prefixIcon: Icon(icon, color: plum),
      suffixIcon: clearSuffix(c),
    ),
  ),
);

Future<void> _editProfile(BuildContext context) async {
  final n = TextEditingController(text: store.name);
  final ph = TextEditingController(text: store.phone);
  DateTime? dob = store.dateOfBirth;
  await _editSheet(
    context,
    'بياناتي',
    [
      _editField(
        n,
        'الاسم الأول والأخير',
        Icons.person_outline,
        hint: 'مثال: فريدة يوسف',
      ),
      _editField(
        ph,
        'رقم التلفون بمفتاح الدولة',
        Icons.phone_outlined,
        hint: 'مثال: +249912345678',
      ),
      StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: InkWell(
            onTap: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: ctx,
                initialDate: dob ?? DateTime(now.year - 25, now.month, now.day),
                firstDate: DateTime(now.year - 100),
                lastDate: DateTime(now.year - 13, now.month, now.day),
                helpText: 'تاريخ ميلادك',
                cancelText: 'إلغاء',
                confirmText: 'اختيار',
              );
              if (picked != null) setSheet(() => dob = picked);
            },
            borderRadius: BorderRadius.circular(16),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: tr('تاريخ الميلاد'),
                helperText: tr('بنحتاجه عشان كوبون عيد ميلادك يوصلك في وقته'),
                prefixIcon: Icon(Icons.cake_outlined, color: plum),
                suffixIcon: Icon(Icons.calendar_month_outlined, color: muted),
              ),
              child: TrText(
                _dobLabel(dob),
                style: TextStyle(
                  color: dob == null ? muted : ink,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ),
      ),
    ],
    () {
      store.name = _normalizeName(n.text);
      store.phone = ph.text.replaceAll(RegExp(r'[\s-]'), '');
      store.dateOfBirth = dob;
    },
    validate: () {
      if (!_isFullName(n.text)) return _fullNameError;
      if (dob == null) return 'اختاري تاريخ ميلادك';
      final v = ph.text.replaceAll(RegExp(r'[\s-]'), '');
      if (!RegExp(
        r'^\+(249\d{9}|966\d{9}|974\d{8}|971\d{9}|965\d{8}|968\d{8}|973\d{8})$',
      ).hasMatch(v)) {
        return 'اكتبي رقم التلفون بمفتاح الدولة، مثال: +249912345678';
      }
      return null;
    },
  );
  // Grant the birthday coupon immediately if she just added her DOB
  // inside her birthday window.
  await store.fetchCoupons();
}

Future<void> _editAddress(BuildContext context) async {
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const AddressPage()),
  );
}

/// Address: GPS pin on map (permission requested), then the customer
/// writes all details textually. Coordinates + text are saved.
/// Real street-map tile providers (countries/cities/streets labelled).
/// CARTO Voyager first; if its tiles fail on the device, the map switches
/// automatically to OpenStreetMap standard, then CARTO light.
const mapTileTemplates = [
  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
  'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png',
];
const mapTileAttributions = [
  '© OpenStreetMap contributors',
  '© OpenStreetMap © CARTO',
  '© OpenStreetMap © CARTO',
];

class AddressPage extends StatefulWidget {
  const AddressPage({super.key});
  @override
  State<AddressPage> createState() => _AddressPageState();
}

class _AddressPageState extends State<AddressPage> {
  final cityC = TextEditingController(text: store.city);
  final districtC = TextEditingController(text: store.district);
  final streetC = TextEditingController(text: store.street);
  final landmarkC = TextEditingController(text: store.landmark);
  final mapC = MapController();
  final appleMapC = AppleMapController();
  bool get _useGoogleMap => false; // free maps only: Apple iOS / OSM Android, no API key
  bool get _useAppleMap => Platform.isIOS && !_useGoogleMap;
  LatLng pin = _safePin(store.lat, store.lng);
  static LatLng _safePin(double? lat, double? lng) {
    bool ok(double? v, double max) =>
        v != null && v.isFinite && v.abs() <= max && v != 0;
    return ok(lat, 90) && ok(lng, 180)
        ? LatLng(lat!, lng!)
        : LatLng(15.6445, 32.4777); // Omdurman
  }

  bool locating = false;
  LatLng? gpsPoint;
  GeoAddress gpsAddress = const GeoAddress();
  final _autoFilled = <String, String>{};
  Timer? _geoDebounce;
  bool _geoBusy = false;

  void _fillIfUntouched(TextEditingController c, String key, String value) {
    if (value.trim().isEmpty) return;
    if (c.text.trim().isEmpty || c.text == _autoFilled[key]) {
      c.text = value.trim();
      _autoFilled[key] = c.text;
    }
  }

  void _scheduleReverseGeocode(LatLng p) {
    _geoDebounce?.cancel();
    _geoDebounce = Timer(const Duration(milliseconds: 700), () => _reverseGeocode(p));
  }

  Future<GeoAddress> _fetchGeo(Uri uri, GeoAddress Function(Object?) parse) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'Gomriya/1.0 (com.jalal.gomriya; contact: lazhaas@gmail.com)');
      req.headers.set('Accept', 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 10));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) return const GeoAddress();
      return parse(jsonDecode(body));
    } finally { client.close(); }
  }

  Future<Object?> _fetchRaw(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'Gomriya/1.0 (com.jalal.gomriya; contact: lazhaas@gmail.com)');
      req.headers.set('Accept', 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 12));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) return null;
      return jsonDecode(body);
    } finally { client.close(); }
  }

  Future<void> _reverseGeocode(LatLng p, {bool force = false}) async {
    if (_geoBusy) { _scheduleReverseGeocode(p); return; }
    _geoBusy = true;
    try {
      final lang = isEnglish ? 'en' : 'ar';
      var geo = const GeoAddress();
      try {
        geo = await _fetchGeo(Uri.parse('https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${p.latitude}&lon=${p.longitude}&zoom=18&addressdetails=1&namedetails=1&accept-language=$lang'), parseNominatim);
      } catch (_) {}
      if (geo.city.isEmpty || geo.district.isEmpty || geo.street.isEmpty) {
        try {
          final alt = await _fetchGeo(Uri.parse('https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=${p.latitude}&longitude=${p.longitude}&localityLanguage=$lang'), parseBigDataCloud);
          geo = GeoAddress(city: geo.city.isNotEmpty ? geo.city : alt.city, district: geo.district.isNotEmpty ? geo.district : alt.district, street: geo.street.isNotEmpty ? geo.street : alt.street, country: geo.country.isNotEmpty ? geo.country : alt.country, landmark: geo.landmark);
        } catch (_) {}
      }
      // Precise street + nearest landmark from nearby named places/roads.
      if (geo.street.isEmpty || geo.landmark.isEmpty) {
        try {
          final q = '[out:json][timeout:8];('
              'node(around:350,${p.latitude},${p.longitude})[name][amenity];'
              'node(around:350,${p.latitude},${p.longitude})[name][shop];'
              'node(around:350,${p.latitude},${p.longitude})[name][tourism];'
              'node(around:350,${p.latitude},${p.longitude})[name][leisure];'
              'way(around:350,${p.latitude},${p.longitude})[name][amenity];'
              'way(around:250,${p.latitude},${p.longitude})[name][highway];'
              ');out center 60;';
          final uri = Uri.parse('https://overpass-api.de/api/interpreter')
              .replace(queryParameters: {'data': q});
          final raw = await _fetchRaw(uri);
          if (raw != null) {
            final street = geo.street.isNotEmpty
                ? geo.street
                : nearestOverpassName(raw, p.latitude, p.longitude, roads: true);
            final landmark = geo.landmark.isNotEmpty
                ? geo.landmark
                : nearestOverpassName(raw, p.latitude, p.longitude, roads: false);
            geo = GeoAddress(city: geo.city, district: geo.district,
                street: street, country: geo.country, landmark: landmark);
          }
        } catch (_) {}
      }
      if (!mounted || geo.isEmpty) return;
      gpsAddress = geo;
      if (force) {
        void setF(TextEditingController c, String k, String v) { if (v.trim().isEmpty) return; c.text = v.trim(); _autoFilled[k] = c.text; }
        setF(cityC, 'city', geo.city); setF(districtC, 'district', geo.district); setF(streetC, 'street', geo.street); setF(landmarkC, 'landmark', geo.landmark);
      } else {
        _fillIfUntouched(cityC, 'city', geo.city);
        _fillIfUntouched(districtC, 'district', geo.district);
        _fillIfUntouched(streetC, 'street', geo.street);
        _fillIfUntouched(landmarkC, 'landmark', geo.landmark);
      }
      setState(() {});
    } catch (_) {} finally { _geoBusy = false; }
  }
  double zoom = 15;
  int tileIndex = 0;
  int tileErrors = 0;
  bool tilesFailed = false;

  @override
  void initState() {
    super.initState();
    // Centre on her current location as soon as the page opens.
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate(auto: true));
  }

  void _onTileError(Object error, StackTrace? stack) {
    tileErrors++;
    if (tileErrors < 6 || !mounted) return;
    if (tileIndex + 1 < mapTileTemplates.length) {
      setState(() {
        tileIndex++;
        tileErrors = 0;
      });
    } else if (!tilesFailed) {
      setState(() => tilesFailed = true);
    }
  }

  void _zoomBy(double delta) {
    final z = (zoom + delta).clamp(4.0, 19.0);
    if (_useAppleMap) {
      appleMapC.zoomBy(delta);
    } else {
      try {
        mapC.move(pin, z);
      } catch (_) {}
    }
    setState(() => zoom = z);
  }

  @override
  void dispose() {
    cityC.dispose();
    districtC.dispose();
    streetC.dispose();
    landmarkC.dispose();
    _geoDebounce?.cancel();
    try {
      mapC.dispose();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _locate({bool auto = false}) async {
    if (!mounted || locating) return;
    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (auto) return;
        if (mounted) {
          snack(
            context,
            'خدمة الموقع مقفولة في تلفونك، فعّليها وحاولي تاني، أو حرّكي الخريطة بنفسك',
          );
        }
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        if (auto) return;
        if (mounted) {
          snack(
            context,
            'إذن الموقع مرفوض، فعّليه من إعدادات التطبيق أو حرّكي الخريطة بنفسك',
          );
        }
        await Geolocator.openAppSettings();
        return;
      }
      if (perm == LocationPermission.denied) {
        if (mounted) {
          snack(
            context,
            'فعّلي إذن الموقع عشان نحدد مكانك على الخريطة، أو حرّكي الخريطة بنفسك',
          );
        }
        return;
      }
      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }
      if (pos == null) {
        if (mounted)
          snack(context, 'ما قدرنا نجيب موقعك هسي، حرّكي الخريطة لحد مكانك');
        return;
      }
      if (!mounted) return;
      if (!pos.latitude.isFinite || !pos.longitude.isFinite) {
        snack(context, 'ما قدرنا نجيب موقعك هسي، حرّكي الخريطة لحد مكانك');
        return;
      }
      pin = LatLng(pos.latitude, pos.longitude);
      gpsPoint = pin;
      unawaited(_reverseGeocode(pin, force: true));
      zoom = 17;
      if (_useAppleMap) {
        appleMapC.move(pin.latitude, pin.longitude, zoom);
      } else {
        try {
          mapC.move(pin, zoom);
        } catch (_) {}
      }
      setState(() {});
      if (!auto) {
        snack(
          context,
          'لقينا موقعك وكتبنا عنوانك تحت، عدّليه لو محتاج',
        );
      }
    } catch (_) {
      if (mounted && !auto)
        snack(context, 'ما قدرنا نجيب موقعك، حرّكي الخريطة لحد مكانك');
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Widget _mapButton(IconData icon, VoidCallback? onTap) => Material(
    color: Colors.white.withValues(alpha: 0.95),
    shape: const CircleBorder(),
    elevation: 3,
    child: IconButton(
      icon: Icon(icon, color: plum),
      onPressed: onTap,
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      padding: EdgeInsets.zero,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: TrText('عنوان التوصيل', style: head(24, plum))),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: const TrText(
            'بنلقط مدينتك وحيّك وشارعك من موقعك ونكتبهم ليك، عدّليهم لو محتاج، وحرّكي الدبوس لحد مكانك بالضبط.',
            style: TextStyle(color: muted, height: 1.6),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              height: 320,
              child: Stack(
                children: [
                  if (_useAppleMap)
                    Positioned.fill(
                      child: AppleMapView(
                        controller: appleMapC,
                        lat: pin.latitude,
                        lng: pin.longitude,
                        zoom: zoom,
                        onCenterChanged: (la, ln) { pin = LatLng(la, ln); _scheduleReverseGeocode(pin); },
                      ),
                    )
                  else
                    FlutterMap(
                    mapController: mapC,
                    options: MapOptions(
                      initialCenter: pin,
                      initialZoom: zoom,
                      minZoom: 4,
                      maxZoom: 19,
                      interactionOptions: const InteractionOptions(
                        flags:
                            InteractiveFlag.drag |
                            InteractiveFlag.pinchZoom |
                            InteractiveFlag.doubleTapZoom |
                            InteractiveFlag.scrollWheelZoom,
                      ),
                      onPositionChanged: (camera, hasGesture) {
                        pin = camera.center;
                        if (hasGesture) _scheduleReverseGeocode(pin);
                        if ((camera.zoom - zoom).abs() > 0.01 && mounted) {
                          setState(() => zoom = camera.zoom);
                        }
                      },
                    ),
                    children: [
                      TileLayer(
                        key: ValueKey('tiles-$tileIndex'),
                        urlTemplate: mapTileTemplates[tileIndex],
                        subdomains: tileIndex == 0 ? const <String>[] : const ['a', 'b', 'c', 'd'],
                        userAgentPackageName: 'com.jalal.gomriya',
                        maxNativeZoom: 19,
                        errorTileCallback: (tile, error, stack) =>
                            _onTileError(error, stack),
                        // NOTE: headers must NOT be const — flutter_map
                        // mutates this map (adds User-Agent), and a const
                        // map throws 'Cannot modify unmodifiable map',
                        // grey-screening the whole page in release.
                        tileProvider: NetworkTileProvider(
                          headers: {
                            'User-Agent':
                                'Gomriya/1.0 (com.jalal.gomriya; contact: lazhaas@gmail.com)',
                            'Accept': 'image/png,image/*',
                          },
                        ),
                        evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
                      ),
                      if (gpsPoint != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: gpsPoint!,
                              width: 22,
                              height: 22,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1A73E8),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x55000000),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      SimpleAttributionLayer(
                        alignment: Alignment.bottomLeft,
                        builder: (_) => TrText(
                          mapTileAttributions[tileIndex],
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                  const IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 40),
                        child: Icon(
                          Icons.location_pin,
                          color: Color(0xFFB3261E),
                          size: 46,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Column(
                      children: [
                        _mapButton(Icons.add, () => _zoomBy(1)),
                        const SizedBox(height: 8),
                        _mapButton(Icons.remove, () => _zoomBy(-1)),
                        const SizedBox(height: 8),
                        _mapButton(
                          Icons.my_location_rounded,
                          locating ? null : () => _locate(),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: TrText(
                        locating
                            ? 'بنجيب موقعك...'
                            : gpsPoint != null
                            ? 'موقعك الحالي في النص'
                            : 'حرّكي الخريطة لمكانك',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: plum,
                        ),
                      ),
                    ),
                  ),
                  if (!_useAppleMap && !_useGoogleMap && tilesFailed)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 16,
                      child: Card(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Expanded(
                                child: TrText(
                                  'الخريطة ما حمّلت، تأكدي من الإنترنت وحاولي تاني. موقعك والدبوس محفوظين.',
                                  style: TextStyle(color: plum, height: 1.5),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  tileIndex = 0;
                                  tileErrors = 0;
                                  tilesFailed = false;
                                }),
                                child: const TrText('حاولي تاني'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              OutlinedButton.icon(
                onPressed: locating ? null : _locate,
                icon: locating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded),
                label: TrText(locating ? 'بنجيب موقعك...' : 'حددي موقعي الحالي'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  foregroundColor: plum,
                  side: const BorderSide(color: plum),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _editField(cityC, 'المدينة *', Icons.location_city_outlined),
              _editField(districtC, 'الحي *', Icons.home_work_outlined),
              _editField(
                streetC,
                'الشارع ورقم البيت *',
                Icons.signpost_outlined,
              ),
              _editField(landmarkC, 'أقرب علامة مميزة *', Icons.flag_outlined),
              const SizedBox(height: 8),
              GradientButton(
                'حفظ العنوان',
                icon: Icons.check_rounded,
                onTap: () async {
                  final missing = [
                    if (cityC.text.trim().isEmpty) 'المدينة',
                    if (districtC.text.trim().isEmpty) 'الحي',
                    if (streetC.text.trim().isEmpty) 'الشارع ورقم البيت',
                    if (landmarkC.text.trim().isEmpty) 'أقرب علامة',
                  ];
                  if (missing.isNotEmpty) {
                    snack(context, 'كمّلي: ${missing.map(tr).join('، ')}');
                    return;
                  }
                  if (!_useAppleMap && !_useGoogleMap) {
                    try {
                      final c = mapC.camera.center;
                      if (c.latitude.isFinite && c.longitude.isFinite) pin = c;
                    } catch (_) {}
                  }
                  final warn = farAddressWarning(
                    gpsLat: gpsPoint?.latitude,
                    gpsLng: gpsPoint?.longitude,
                    pinLat: pin.latitude,
                    pinLng: pin.longitude,
                    writtenCity: cityC.text,
                    gpsCity: gpsAddress.city,
                    gpsCountry: gpsAddress.country,
                  );
                  if (warn != null) {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: TrText('متأكدة من العنوان؟'),
                        content: TrText(warn),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(d, false),
                              child: const TrText('أعدّل العنوان')),
                          FilledButton(
                              onPressed: () => Navigator.pop(d, true),
                              child: const TrText('أيوه، متأكدة')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                  }
                  store
                    ..city = cityC.text.trim()
                    ..district = districtC.text.trim()
                    ..street = streetC.text.trim()
                    ..landmark = landmarkC.text.trim()
                    ..address = store.composedAddress
                    ..lat = pin.latitude
                    ..lng = pin.longitude;
                  try {
                    await store.save();
                    await store.syncProfile();
                  } catch (_) {
                    if (context.mounted) {
                      snack(
                        context,
                        'ما قدرنا نحفظ العنوان هسي، حاولي مرة أخرى',
                      );
                    }
                    return;
                  }
                  if (context.mounted) {
                    snack(context, 'اتحفظ عنوانك وموقعك على الخريطة');
                    Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Future<void> _editSizes(BuildContext context) async {
  final picked = Map<String, String>.from(store.sizes);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: cream,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        Widget chips(String key, List<String> options) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in options)
              Pressable(
                onTap: () => setSheet(() => picked[key] = o),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: picked[key] == o ? plumGradient : null,
                    color: picked[key] == o ? null : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: picked[key] == o ? Colors.transparent : line),
                  ),
                  child: TrText(o, style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: picked[key] == o ? Colors.white : plum,
                  )),
                ),
              ),
          ],
        );
        Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 10),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: TrText(t, style: head(17, plum)),
          ),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(22, 22, 22, MediaQuery.of(ctx).viewInsets.bottom + 26),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  const AnimatedDove(size: 44),
                  const SizedBox(width: 10),
                  TrText('مقاساتي', style: head(24, plum)),
                ]),
                const SizedBox(height: 6),
                const TrText(
                  'اختاري مقاسك مرة واحدة، ونقترحه ليك مع كل قطعة',
                  style: TextStyle(color: muted, height: 1.6),
                ),
                label('مقاس العباية'),
                chips('عباية', const ['S', 'M', 'L', 'XL', '2XL']),
                label('مقاس الفستان'),
                chips('فستان', const ['S', 'M', 'L', 'XL', '2XL']),
                label('مقاس الحذاء'),
                chips('حذاء', const ['36', '37', '38', '39', '40', '41', '42']),
                const SizedBox(height: 22),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TrText('دليل القياس بالسنتيمتر', style: head(17, plum)),
                ),
                const SizedBox(height: 10),
                sizeGuideTable(),
                const SizedBox(height: 10),
                const TrText(
                  'لو محتارة بين مقاسين اختاري الأكبر للراحة، والعبايات الواسعة مقاسها مريح غالباً',
                  style: TextStyle(color: muted, fontSize: 13, height: 1.6),
                ),
                const SizedBox(height: 20),
                GradientButton(
                  'حفظ',
                  icon: Icons.check_rounded,
                  onTap: () async {
                    store.sizes = picked;
                    await store.save();
                    await store.syncProfile();
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) snack(context, 'اتحفظت مقاساتك');
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class FavouritesPage extends StatelessWidget {
  const FavouritesPage({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (_, _) {
      final saved = <String, Product>{
        for (final p in catalogue.where(
          (p) => store.favourites.contains(p.id),
        ))
          p.id: p,
        for (final e in store.favouriteProducts)
          '${e['id']}': Product(
            '${e['id']}',
            '${e['name']}',
            '${e['desc'] ?? ''}',
            '${e['image']}',
            (e['priceSar'] as num?) ?? 0,
            oldPriceSar: e['oldPriceSar'] as num?,
            sizes: ((e['sizes'] as List?) ?? const []).map((x) => '$x').toList(),
            colors: ((e['colors'] as List?) ?? const []).map((x) => '$x').toList(),
            images: ((e['images'] as List?) ?? const []).map((x) => '$x').toList(),
            category: '${e['category'] ?? 'فساتين'}',
            goodsId: '${e['goodsId'] ?? ''}',
          ),
      };
      final items = [
        for (final id in store.favourites)
          if (saved[id] != null) saved[id]!,
      ];
      return Scaffold(
        appBar: AppBar(title: TrText('المفضلة', style: head(26, plum))),
        body: items.isEmpty
            ? emptyState(
                Icons.favorite_border,
                'لا قطع محفوظة بعد',
                'اضغطي القلب على أي قطعة عجبتك وحتلقيها هنا',
              )
            : GridView.builder(
                padding: const EdgeInsets.all(18),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 0.56,
                ),
                itemCount: items.length,
                itemBuilder: (_, i) =>
                    ProductCard(items[i], width: double.infinity),
              ),
      );
    },
  );
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => store.syncOrders());
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (_, _) => Scaffold(
      appBar: AppBar(title: TrText('إشعاراتي', style: head(26, plum))),
      body: store.orders.isEmpty
          ? emptyState(
              Icons.notifications_outlined,
              'لا إشعارات بعد',
              'تحديثات طلباتك حتظهر هنا أول بأول',
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final o in store.orders)
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: const BorderSide(color: line),
                    ),
                    child: ListTile(
                      leading: const AnimatedDove(size: 42),
                      title: TrText(
                        'طلب رقم ${o['no']}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: TrText('${o['status']}'),
                    ),
                  ),
              ],
            ),
    ),
  );
}

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final msgC = TextEditingController();
  bool sending = false;
  Future<void> send() async {
    if (msgC.text.trim().length < 3) {
      snack(context, 'اكتبي رسالتك أولاً');
      return;
    }
    setState(() => sending = true);
    try {
      final client = Supabase.instance.client;
      await client.from('support_messages').insert({
        'user_id': client.auth.currentUser?.id,
        'customer_name': store.name,
        'customer_email': store.email,
        'customer_phone': store.phone,
        'message': msgC.text.trim(),
      });
    } catch (_) {}
    if (!mounted) return;
    setState(() => sending = false);
    msgC.clear();
    snack(context, 'وصلت رسالتك، الدعم الفني حيرد عليك خلال ساعات العمل');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: TrText('الدعم الفني', style: head(26, plum))),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Center(child: AnimatedDove(size: 96, flying: true)),
        const SizedBox(height: 10),
        TrText(
          'كيف نقدر نساعدك؟',
          style: head(24, plum),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        for (final q in const [
          (
            'كم بتاخد الشحنة؟',
            'غالباً من 10 إلى 15 يوم من تأكيد الدفع، وبتتابعي كل مرحلة من صفحة طلباتي.',
          ),
          (
            'كيف أدفع؟',
            'ببنكك من داخل التطبيق، وترفعي إشعار التحويل، وبنأكد الدفع بعد مراجعته.',
          ),
          ('غلطت في المقاس؟', 'تواصلي معانا قبل ما نشتري القطعة ونعدّله ليك.'),
        ])
          Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: line),
            ),
            child: ExpansionTile(
              title: TrText(
                q.$1,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: TrText(
                    q.$2,
                    style: const TextStyle(color: muted, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 18),
        TextField(
          controller: msgC,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: tr('رسالتك للدعم الفني'),
            alignLabelWithHint: true,
            suffixIcon: clearSuffix(msgC),
          ),
        ),
        const SizedBox(height: 16),
        GradientButton(
          'إرسال الرسالة',
          icon: Icons.send_rounded,
          busy: sending,
          onTap: send,
        ),
      ],
    ),
  );
}

/// مسار عضويتي: attractive path of all tiers, current position,
/// remaining to each tier, benefits, and earn/redeem in simple Sudanese.
class PointsPage extends StatelessWidget {
  const PointsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final tier = store.tier;
    const benefits = [
      'كوبون عضوية 5%، و100 نقطة لكل طلب مؤكد',
      'كوبون عضوية 10%، و100 نقطة لكل طلب مؤكد',
      'كوبون عضوية 15%',
      'كوبون عضوية 20% وشحن مجاني دايماً',
    ];
    const icons = [
      Icons.eco_rounded,
      Icons.star_rounded,
      Icons.workspace_premium_rounded,
      Icons.auto_awesome_rounded,
    ];
    Widget info(String title, IconData icon, String body) => Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: terracotta),
                const SizedBox(width: 8),
                TrText(title, style: head(20, plum)),
              ],
            ),
            const SizedBox(height: 8),
            TrText(
              body,
              style: const TextStyle(fontSize: 15.5, height: 1.85, color: ink),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: TrText('مسار عضويتي', style: head(26, plum))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: plumGradient,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const AnimatedDove(size: 54),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TrText(
                        'إنتي هسي عضوية ${tier.name}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TrText(
                  'عندك ${fmt(store.points)} نقطة، و${store.qualifyingOrders} طلبات مؤكدة.',
                  style: const TextStyle(
                    color: Color(0xFFFFE9D6),
                    height: 1.75,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: tier.progress,
                    minHeight: 9,
                    backgroundColor: const Color(0x33FFFFFF),
                    color: const Color(0xFFE3B86B),
                  ),
                ),
                const SizedBox(height: 8),
                TrText(
                  tier.isTop
                      ? 'وصلتي أعلى عضوية، مبروك عليك قُمرية'
                      : 'باقي ليك ${tier.ordersToNext} طلبات مؤكدة وتوصلي ${tier.nextName}.',
                  style: const TextStyle(color: Color(0xFFF3D9E4), height: 1.7),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TrText('مسارك خطوة خطوة', style: head(22, plum)),
          const SizedBox(height: 6),
          const TrText(
            'عضويتك بتزيد بطلباتك المؤكدة بس.',
            style: TextStyle(color: muted, height: 1.7),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < 4; i++) ...[
            Builder(
              builder: (_) {
                final current = i == tier.index;
                final reached = i < tier.index;
                final needOrders =
                    (PointsRules.tierOrders[i] - store.qualifyingOrders).clamp(
                      0,
                      PointsRules.tierOrders[i],
                    );
                return Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: current ? plumGradient : null,
                    color: current ? null : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: current ? gold : line,
                      width: current ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: reached || current ? goldGradient : null,
                          color: reached || current ? null : soft,
                        ),
                        child: Icon(
                          reached ? Icons.check_rounded : icons[i],
                          color: reached || current ? Colors.white : muted,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                TrText(
                                  PointsRules.tierNames[i],
                                  style: head(
                                    21,
                                    current ? Colors.white : plum,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (current)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: gold,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: const TrText(
                                      'إنتي هنا',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                if (reached)
                                  const TrText(
                                    'وصلتيها',
                                    style: TextStyle(
                                      color: terracotta,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TrText(
                              i == 0
                                  ? 'بتبدأ معاك من أول ما تسجلي حسابك.'
                                  : 'شرطها: ${PointsRules.tierOrders[i]} طلبات مؤكدة.',
                              style: TextStyle(
                                color: current ? const Color(0xFFFFE9D6) : ink,
                                height: 1.7,
                              ),
                            ),
                            TrText(
                              'مزاياها: ${benefits[i]}.',
                              style: TextStyle(
                                color: current
                                    ? const Color(0xFFF3D9E4)
                                    : muted,
                                height: 1.7,
                              ),
                            ),
                            if (!reached && !current)
                              TrText(
                                'باقي ليك ليها: $needOrders طلبات مؤكدة.',
                                style: const TextStyle(
                                  color: terracotta,
                                  fontWeight: FontWeight.w800,
                                  height: 1.7,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (i < 3)
              Padding(
                padding: const EdgeInsets.only(right: 45),
                child: Container(
                  width: 3,
                  height: 26,
                  color: i < tier.index ? gold : line,
                ),
              ),
          ],
          const SizedBox(height: 20),
          info(
            'نقاطك بتزيد كيف؟',
            Icons.stars_rounded,
            'كل طلب مؤكد = 100 نقطة، مهما كانت قيمته. وكل صديقة تدعيها وتعمل أول طلب مؤكد = 100 نقطة ليك.\n'
                'النقاط بتتضاف بعد تأكيد الدفع، ولو اتلغى الطلب بتتخصم نقاطه.',
          ),
          const SizedBox(height: 12),
          info(
            'تستبدليها كيف؟',
            Icons.local_offer_rounded,
            'كل 500 نقطة = كوبون خصم 10% على قيمة القطع، بحد أقصى 50 SAR.\n'
                'عضويتك ما بتنزل لما تستبدلي نقاطك.',
          ),
          const SizedBox(height: 12),
          info(
            'مثال من طلباتك',
            Icons.lightbulb_outline_rounded,
            'لو عندك 3 طلبات مؤكدة: عضويتك فضية، وكسبتي 300 نقطة من الطلبات دي.',
          ),
        ],
      ),
    );
  }
}


class ReferralPage extends StatefulWidget {
  const ReferralPage({super.key});
  @override
  State<ReferralPage> createState() => _ReferralPageState();
}

class _ReferralPageState extends State<ReferralPage> {
  final codeC = TextEditingController();
  String code = '';
  ({int invited, int rewarded, int points}) stats = (
    invited: 0,
    rewarded: 0,
    points: 0,
  );
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await store.ensureReferralCode();
    final st = await store.referralStats();
    if (mounted) {
      setState(() {
        code = c;
        stats = st;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: TrText('دعوة صديقاتك', style: head(25, plum))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: plumGradient,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.card_giftcard_rounded,
                  color: Color(0xFFE3B86B),
                  size: 38,
                ),
                const SizedBox(height: 12),
                const TrText(
                  'ادعي صديقتك لقُمرية',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const TrText(
                  'صديقتك بتاخد كوبون خصم 10% أول ما تسجل بكودك، وإنتي بتاخدي 100 نقطة بعد أول طلب مؤكد ومدفوع ليها. ولو 5 صديقات طلبوا بيوصلك كوبون 20% (بحد أقصى 60 SAR)، و10 صديقات كوبون 25% (بحد أقصى 80 SAR).',
                  style: TextStyle(color: Color(0xFFF3D9E4), height: 1.7),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x66E3B86B)),
                  ),
                  child: TrText(
                    loading
                        ? 'بنجهز كودك...'
                        : code.isEmpty
                        ? 'كودك بيظهر بعد تسجيل الدخول'
                        : code,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: gold,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.copy_rounded),
                  label: const TrText('انسخي رسالة الدعوة'),
                  onPressed: code.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: ReferralRules.shareText(code),
                            ),
                          );
                          if (context.mounted) {
                            snack(
                              context,
                              'اتنسخت رسالة الدعوة، الصقيها لصديقتك في أي مكان',
                            );
                          }
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _statCard('${stats.invited}', 'صديقة سجلت')),
              const SizedBox(width: 12),
              Expanded(child: _statCard('${stats.rewarded}', 'طلب مؤكد')),
              const SizedBox(width: 12),
              Expanded(child: _statCard('${stats.points}', 'نقطة دعوات')),
            ],
          ),
          const SizedBox(height: 22),
          TrText('عندك كود دعوة من صديقة؟', style: head(20, plum)),
          const SizedBox(height: 8),
          const TrText(
            'اكتبيه هنا قبل أول طلب ليك، وحيوصلك كوبون خصم 10% في كوبوناتك. كل حساب بيستعمل كود دعوة واحد بس.',
            style: TextStyle(color: muted, height: 1.6),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: codeC,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: tr('GMR-XXXXXX'),
                    prefixIcon: Icon(
                      Icons.card_giftcard_outlined,
                      color: plum,
                    ),
                    suffixIcon: clearSuffix(codeC),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: terracotta),
                onPressed: () async {
                  final msg = await store.claimReferral(codeC.text);
                  if (context.mounted && msg != null) snack(context, msg);
                  _load();
                },
                child: const TrText('تفعيل'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statCard(String v, String l) => Card(
    elevation: 0,
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: line),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          TrText(
            v,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: plum,
            ),
          ),
          TrText(l, style: const TextStyle(color: muted, fontSize: 12.5)),
        ],
      ),
    ),
  );
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = line..strokeWidth = 2;
    for (double y = 8; y < size.height - 8; y += 12) {
      canvas.drawLine(Offset(1, y), Offset(1, y + 6), paint);
    }
  }
  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

class CouponsPage extends StatefulWidget {
  const CouponsPage({super.key, this.pickMode = false});
  final bool pickMode;
  @override
  State<CouponsPage> createState() => _CouponsPageState();
}

class _CouponsPageState extends State<CouponsPage> {
  List<Map<String, dynamic>>? rows;
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    _load();
    // Live countdown: re-render every second; expired coupons vanish.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await store.fetchCoupons();
    if (mounted) setState(() => rows = r);
  }

  Widget _section(String title, List<Map<String, dynamic>> list) {
    if (list.isEmpty) return const SizedBox.shrink();
    // Group by category inside the section, categories in a fixed order.
    const order = [
      'الترحيب',
      'العضوية',
      'عيد الميلاد',
      'النقاط',
      'عجلة ومفاجآت',
      'الدعوات',
      'الشحن',
      'عروض قُمرية',
    ];
    final byCat = <String, List<Map<String, dynamic>>>{};
    for (final r in list) {
      byCat
          .putIfAbsent(
            CouponRules.categoryFor('${r['code']}', '${r['title'] ?? ''}'),
            () => [],
          )
          .add(r);
    }
    final cats = byCat.keys.toList()
      ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: TrText('$title (${list.length})', style: head(21, plum)),
        ),
        for (final cat in cats) for (final r in byCat[cat]!) _card(r),
      ],
    );
  }

  Widget _card(Map<String, dynamic> r) {
    final code = '${r['code']}';
    final status = CouponRules.statusFor(r);
    final active = status == 'active';
    final percent =
        (r['percent'] as num?)?.toInt() ?? CouponRules.percentForCode(code);
    final selected = store.coupon == code;
    return Pressable(
      onTap: () async {
        if (!active) {
          snack(
            context,
            status == 'used'
                ? 'هذا الكوبون استُعمل من قبل'
                : 'هذا الكوبون انتهت صلاحيته',
          );
          return;
        }
        final err = await store.validateCoupon(code);
        if (!context.mounted) return;
        if (err != null) {
          snack(context, err);
          return;
        }
        store.coupon = code;
        await store.save();
        if (widget.pickMode && context.mounted) { Navigator.pop(context, code); return; }
        if (mounted) setState(() {});
        if (context.mounted) snack(context, 'طُبّق كوبون $code، يظهر في سلتك');
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: active ? Colors.white : const Color(0xFFF3ECE6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: selected ? gold : line, width: selected ? 2.5 : 1),
          boxShadow: const [BoxShadow(color: Color(0x1AB06242), blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 92,
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
                decoration: BoxDecoration(
                  gradient: active ? plumGradient : null,
                  color: active ? null : const Color(0xFFE8DDD5),
                  borderRadius: const BorderRadiusDirectional.horizontal(start: Radius.circular(24)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TrText(
                      percent > 0 ? '$percent%' : 'شحن',
                      style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900, color: active ? Colors.white : muted),
                    ),
                    TrText(
                      percent > 0 ? 'خصم' : 'مجاني',
                      style: TextStyle(color: active ? const Color(0xFFFFE1BE) : muted, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 18,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(size: const Size(2, double.infinity), painter: _DashedLinePainter()),
                    const Positioned(top: -10, child: CircleAvatar(radius: 10, backgroundColor: cream)),
                    const Positioned(bottom: -10, child: CircleAvatar(radius: 10, backgroundColor: cream)),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: TrText('${r['title'] ?? code}', maxLines: 1, style: head(17, active ? plum : muted))),
                          if (selected)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(gradient: goldGradient, borderRadius: BorderRadius.circular(99)),
                              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.check_rounded, size: 14, color: Colors.white),
                                SizedBox(width: 4),
                                TrText('مطبّق في سلتك', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                              ]),
                            )
                          else if (!active)
                            TrText(CouponRules.statusLabel(status), style: const TextStyle(color: terracotta, fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TrText(CouponRules.benefitFor(code, percent), maxLines: 2, style: TextStyle(fontSize: 13.5, color: active ? ink : muted, height: 1.45)),
                      const SizedBox(height: 10),
                      if (active) Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.schedule_rounded, size: 15, color: terracotta),
                        const SizedBox(width: 5),
                        TrText(couponCountdownLabel(r), style: const TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ]),
                      if (active && selected) ...[
                        const SizedBox(height: 8),
                        const TrText(
                          'مطبّق، كمّلي طلبك من السلة',
                          style: TextStyle(fontWeight: FontWeight.w800, color: terracotta, fontSize: 12.5),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String text, bool active) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: active ? soft : Colors.white,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: line),
    ),
    child: TrText(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: active ? const Color(0xFFFFE9D6) : muted,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final list = rows;
    return Scaffold(
      appBar: AppBar(title: TrText('كوبوناتي', style: head(26, plum))),
      body: list == null
          ? const Center(child: CircularProgressIndicator(color: plum))
          : RefreshIndicator(
              color: plum,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  const TrText(
                    'كوبوناتك المحفوظة في حسابك',
                    style: TextStyle(color: muted, fontSize: 16, height: 1.6),
                  ),
                  const SizedBox(height: 14),
                  if (list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 36),
                      child: TrText(
                        'ما عندك كوبونات هسي، كوبونات العضوية والنقاط والمفاجآت بتظهر هنا أول ما توصلك',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, height: 1.7),
                      ),
                    ),
                  _section(
                    'جاهزة للاستعمال',
                    list
                        .where((r) => CouponRules.statusFor(r) == 'active')
                        .toList(),
                  ),
                  _section(
                    'مستعملة',
                    list
                        .where((r) => CouponRules.statusFor(r) == 'used')
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    elevation: 0,
                    color: soft,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: ListTile(
                      leading: const Icon(Icons.stars, color: gold),
                      title: TrText(
                        'نقاطك بتزيد مع كل طلب',
                        style: head(19, plum),
                      ),
                      subtitle: TrText(
                        'عندك ${fmt(store.points)} نقطة. كل 500 نقطة = خصم 10% بحد أقصى 50 SAR',
                      ),
                      trailing: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: plum),
                        onPressed: () async {
                          final err = await store.redeemPoints();
                          if (!context.mounted) return;
                          if (err == null) {
                            store.coupon = PointsRules.redeemCode;
                            await store.save();
                            await _load();
                          }
                          if (context.mounted) {
                            snack(
                              context,
                              err ?? 'تم الاستبدال، كوبون PTS10 جاهز في سلتك (10% حتى 50 SAR)',
                            );
                          }
                        },
                        child: const TrText('استبدلي'),
                      ),
                    ),
                  ),
                ],
              ),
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
      appBar: AppBar(title: TrText(doc.title, style: head(23, plum))),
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
          TrText(doc.title, style: head(28, plum), textAlign: TextAlign.center),
          const SizedBox(height: 18),
          for (final s in doc.sections) ...[
            TrText(s.$1, style: head(20, plum)),
            const SizedBox(height: 6),
            TrText(
              s.$2,
              style: const TextStyle(fontSize: 16, height: 1.9, color: ink),
            ),
            const SizedBox(height: 18),
          ],
          if (doc.title == 'عن قُمرية') ...[
            const SizedBox(height: 26),
            const Center(
              child: TrText(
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


/// Real ticking countdown for the 60-minute game-coupon window.
class GameCountdown extends StatelessWidget {
  const GameCountdown({super.key, required this.expiresAt, this.light = false});
  final DateTime expiresAt;
  final bool light;
  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
    builder: (_, _) {
      final left = expiresAt.difference(DateTime.now());
      if (left.isNegative) {
        return TrText('انتهت الـ60 دقيقة وراح الخصم الإضافي، فرصتك التانية في المفاجأة الجاية',
            textAlign: TextAlign.center,
            style: TextStyle(color: light ? Colors.white : terracotta, fontWeight: FontWeight.w800, height: 1.6));
      }
      final m = left.inMinutes.toString().padLeft(2, '0');
      final sec = left.inSeconds.remainder(60).toString().padLeft(2, '0');
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFB3261E),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.timer_rounded, color: Colors.white, size: 19),
          const SizedBox(width: 8),
          TrText('اطلبي خلال $m:$sec عشان يفضل خصمك الإضافي',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
        ]),
      );
    },
  );
}

/// اتعلمي قُمرية: professional ad-style tutorial video (real Gomriya
/// screens, zooms, captions) — fetch, buy, track, coupons, membership.
class LearnGomriyaPage extends StatefulWidget {
  const LearnGomriyaPage({super.key});
  @override
  State<LearnGomriyaPage> createState() => _LearnGomriyaPageState();
}

class _LearnGomriyaPageState extends State<LearnGomriyaPage> {
  late final VideoPlayerController _c;
  bool ready = false;
  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.asset('assets/video/learn-gomriya.mp4')
      ..setLooping(true)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => ready = true);
        _c.play();
      });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: plum,
    appBar: AppBar(
      backgroundColor: plum,
      foregroundColor: Colors.white,
      title: TrText('اتعلمي قُمرية', style: head(23, Colors.white)),
    ),
    body: Column(
      children: [
        Expanded(
          child: Center(
            child: ready
                ? GestureDetector(
                    onTap: () => setState(
                        () => _c.value.isPlaying ? _c.pause() : _c.play()),
                    child: AspectRatio(
                      aspectRatio: _c.value.aspectRatio,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          VideoPlayer(_c),
                          if (!_c.value.isPlaying)
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: const BoxDecoration(
                                  color: Color(0x99000000), shape: BoxShape.circle),
                              child: const Icon(Icons.play_arrow_rounded,
                                  color: Colors.white, size: 44),
                            ),
                        ],
                      ),
                    ),
                  )
                : const CircularProgressIndicator(color: Color(0xFFFFE1BE)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 26),
          child: Column(
            children: [
              if (ready)
                VideoProgressIndicator(_c,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(
                        playedColor: Color(0xFFE3B86B),
                        bufferedColor: Color(0x66FFFFFF),
                        backgroundColor: Color(0x33FFFFFF))),
              const SizedBox(height: 14),
              const TrText(
                'الصقي رابط قطعتك من شي إن، ادفعي ببنكك، وتابعي طلبك لحد بابك خلال 10 إلى 15 يوم',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFFFE9D6), height: 1.7),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
