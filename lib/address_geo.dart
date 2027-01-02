import 'dart:math' as math;

/// Pure address helpers: reverse-geocode parsing + distance warning.
class GeoAddress {
  const GeoAddress({this.city = '', this.district = '', this.street = '', this.country = '', this.landmark = ''});
  final String city, district, street, country, landmark;
  bool get isEmpty => city.isEmpty && district.isEmpty && street.isEmpty && landmark.isEmpty;
}

/// Parse a Nominatim reverse response (free, no key).
GeoAddress parseNominatim(Object? json) {
  if (json is! Map) return const GeoAddress();
  final a = json['address'];
  if (a is! Map) return const GeoAddress();
  String g(List<String> ks) {
    for (final k in ks) {
      final v = '${a[k] ?? ''}'.trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  final road = g(['road', 'pedestrian', 'path', 'residential', 'living_street']);
  final house = g(['house_number', 'house_name']);
  // Nearest named place at the pin itself (shop, mosque, school, mall…)
  var landmark = g(['amenity', 'shop', 'tourism', 'leisure', 'office',
      'building', 'healthcare', 'place_of_worship', 'public_building']);
  final name = '${json['name'] ?? ''}'.trim();
  if (landmark.isEmpty && name.isNotEmpty && name != road) landmark = name;
  return GeoAddress(
    city: g(['city', 'town', 'village', 'municipality', 'county', 'state']),
    district: g(['suburb', 'neighbourhood', 'quarter', 'city_district', 'district']),
    street: [road, house].where((e) => e.isNotEmpty).join(' '),
    country: g(['country']),
    landmark: landmark,
  );
}

double distanceKm(double la1, double ln1, double la2, double ln2) {
  const r = 6371.0;
  final dLa = (la2 - la1) * math.pi / 180;
  final dLn = (ln2 - ln1) * math.pi / 180;
  final h = math.sin(dLa / 2) * math.sin(dLa / 2) +
      math.cos(la1 * math.pi / 180) *
          math.cos(la2 * math.pi / 180) *
          math.sin(dLn / 2) *
          math.sin(dLn / 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// Warn when the saved pin is far from the phone's real GPS, or the
/// written city clearly differs from the GPS city (e.g. writing a
/// Sudan address while physically in Qatar).
String? farAddressWarning({
  required double? gpsLat,
  required double? gpsLng,
  required double pinLat,
  required double pinLng,
  String writtenCity = '',
  String gpsCity = '',
  String gpsCountry = '',
}) {
  if (gpsLat == null || gpsLng == null) return null;
  final km = distanceKm(gpsLat, gpsLng, pinLat, pinLng);
  final cityMismatch = writtenCity.trim().isNotEmpty &&
      gpsCity.trim().isNotEmpty &&
      !writtenCity.contains(gpsCity.trim()) &&
      !gpsCity.contains(writtenCity.trim());
  if (km > 25 || cityMismatch) {
    final where = [gpsCity, gpsCountry].where((e) => e.trim().isNotEmpty).join('، ');
    if (where.isNotEmpty && km > 25) {
      return 'إنتي بعيدة من المكان المكتوب (موقعك الحالي: $where)، المسافة حوالي ${km.round()} كم. متأكدة إن ده عنوان التوصيل الصحيح؟';
    }
    if (where.isNotEmpty) {
      return 'إنتي بعيدة من المكان المكتوب (موقعك الحالي: $where). متأكدة إن ده عنوان التوصيل الصحيح؟';
    }
    if (km > 25) {
      return 'إنتي بعيدة من المكان المكتوب، المسافة حوالي ${km.round()} كم. متأكدة إن ده عنوان التوصيل الصحيح؟';
    }
    return 'إنتي بعيدة من المكان المكتوب. متأكدة إن ده عنوان التوصيل الصحيح؟';
  }
  return null;
}

/// Parse BigDataCloud free reverse-geocode (no key) as fallback.
GeoAddress parseBigDataCloud(Object? json) {
  if (json is! Map) return const GeoAddress();
  String g(String k) => '${json[k] ?? ''}'.trim();
  var district = '', street = '';
  final info = json['localityInfo'];
  if (info is Map) {
    for (final key in ['administrative', 'informative']) {
      final list = info[key];
      if (list is List) {
        for (final e in list) {
          if (e is Map) {
            final name = '${e['name'] ?? ''}'.trim();
            final desc = '${e['description'] ?? ''}'.toLowerCase();
            if (name.isEmpty) continue;
            if (district.isEmpty && (desc.contains('suburb') || desc.contains('neighbourhood') || desc.contains('district') || desc.contains('quarter'))) district = name;
            if (street.isEmpty && (desc.contains('road') || desc.contains('street'))) street = name;
          }
        }
      }
    }
  }
  return GeoAddress(
    city: g('city').isNotEmpty ? g('city') : g('locality'),
    district: district.isNotEmpty ? district : g('locality'),
    street: street,
    country: g('countryName'),
  );
}


/// Nearest named place / road from an Overpass response, by real distance
/// to the pin. Used to fill street + nearest landmark precisely when the
/// reverse geocoder only returns city/district.
String nearestOverpassName(Object? json, double lat, double lng,
    {required bool roads}) {
  if (json is! Map) return '';
  final elements = json['elements'];
  if (elements is! List) return '';
  var best = '';
  var bestKm = 1e9;
  for (final e in elements) {
    if (e is! Map) continue;
    final tags = e['tags'];
    if (tags is! Map) continue;
    final name = '${tags['name'] ?? tags['name:ar'] ?? ''}'.trim();
    if (name.isEmpty) continue;
    if (roads && tags['highway'] == null) continue;
    if (!roads && tags['highway'] != null) continue;
    double? la, ln;
    if (e['lat'] is num && e['lon'] is num) {
      la = (e['lat'] as num).toDouble();
      ln = (e['lon'] as num).toDouble();
    } else if (e['center'] is Map) {
      final c = e['center'] as Map;
      if (c['lat'] is num && c['lon'] is num) {
        la = (c['lat'] as num).toDouble();
        ln = (c['lon'] as num).toDouble();
      }
    }
    if (la == null || ln == null) continue;
    final km = distanceKm(lat, lng, la, ln);
    if (km < bestKm) {
      bestKm = km;
      best = name;
    }
  }
  return bestKm <= 0.6 ? best : '';
}
