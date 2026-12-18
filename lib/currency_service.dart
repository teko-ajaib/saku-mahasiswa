import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class CurrencyResult {
  final double rate;
  final String date;
  final bool isFromCache;
  final String? warning;

  CurrencyResult({
    required this.rate,
    required this.date,
    required this.isFromCache,
    this.warning,
  });
}

class CurrencyService {
  // Sumber Public API Frankfurter (data European Central Bank)
  static const String _baseUrl = 'https://api.frankfurter.app/latest';

  static Future<CurrencyResult> getRateToIdr(String fromCurrency) async {
    final prefs = await SharedPreferences.getInstance();
    final cacheKeyRate = 'rate_${fromCurrency}_IDR';
    final cacheKeyDate = 'date_${fromCurrency}_IDR';

    try {
      final uri = Uri.parse('$_baseUrl?from=$fromCurrency&to=IDR');
      final response = await http.get(uri).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final rate = (data['rates']['IDR'] as num).toDouble();
        final date = data['date'] as String;

        // Simpan cache untuk mode offline
        await prefs.setDouble(cacheKeyRate, rate);
        await prefs.setString(cacheKeyDate, date);

        return CurrencyResult(rate: rate, date: date, isFromCache: false);
      } else {
        throw Exception('Server mengembalikan kode ${response.statusCode}');
      }
    } on SocketException {
      return _fallbackCache(
          prefs, cacheKeyRate, cacheKeyDate, 'Tidak ada koneksi internet.');
    } on TimeoutException {
      return _fallbackCache(
          prefs, cacheKeyRate, cacheKeyDate, 'Koneksi timeout.');
    } catch (e) {
      return _fallbackCache(
          prefs, cacheKeyRate, cacheKeyDate, 'Gagal memuat kurs terbaru.');
    }
  }

  static CurrencyResult _fallbackCache(
    SharedPreferences prefs,
    String keyRate,
    String keyDate,
    String reason,
  ) {
    final cachedRate = prefs.getDouble(keyRate);
    final cachedDate = prefs.getString(keyDate);

    if (cachedRate != null && cachedDate != null) {
      return CurrencyResult(
        rate: cachedRate,
        date: cachedDate,
        isFromCache: true,
        warning: '$reason Menampilkan kurs tersimpan (offline).',
      );
    }
    throw Exception('$reason Belum ada data kurs tersimpan di perangkat.');
  }
}