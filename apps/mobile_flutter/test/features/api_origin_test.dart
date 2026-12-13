import 'package:agrovision/core/config/api_origin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts a plain http origin and strips a trailing slash', () {
    expect(normalizeApiOrigin('http://192.168.0.10:8010'), 'http://192.168.0.10:8010');
    expect(normalizeApiOrigin(' http://192.168.0.10:8010/ '), 'http://192.168.0.10:8010');
    expect(normalizeApiOrigin('https://agro.example.kz'), 'https://agro.example.kz');
  });

  test('rejects values that are not an origin', () {
    expect(normalizeApiOrigin(''), isNull);
    expect(normalizeApiOrigin('192.168.0.10:8010'), isNull);
    expect(normalizeApiOrigin('ftp://192.168.0.10'), isNull);
    expect(normalizeApiOrigin('http://192.168.0.10:8010/v1'), isNull);
    expect(normalizeApiOrigin('http://192.168.0.10:8010?x=1'), isNull);
  });
}
