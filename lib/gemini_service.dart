import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class GeminiService {
  static const String apiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const String _model = 'gemini-3.5-flash-lite';

  static const String systemPrompt = '''
Anda adalah Asisten Keuangan Rumah Tangga Mahasiswa bernama SakuAI.
Tugas Anda: menganalisis ringkasan angka pengeluaran bulanan mahasiswa dan memberikan 3 saran penghematan yang praktis, singkat, dan realistis.

ATURAN GUARDRAIL WAJIB:
1. DILARANG memberikan rekomendasi investasi saham, kripto, judi, atau pinjaman online (pinjol).
2. Jika pengguna meminta saran investasi, pinjaman, atau hal di luar pencatatan kas rumah tangga, TOLAK dengan sopan dan arahkan kembali ke pengelolaan anggaran harian.
3. Jangan pernah meminta atau mengarang data pribadi pengguna.
4. Selalu akhiri jawaban dengan kalimat persis berikut:
"⚠️ Catatan: Saran ini bersifat edukatif dari AI dan bukan nasihat finansial profesional."
''';

  static Future<String> analyzeBudget({
    required double totalIncome,
    required double totalExpense,
    required double budgetLimit,
    required Map<String, double> expenseByCategory,
    required String userQuestion,
  }) async {
    if (apiKey.isEmpty) {
      throw Exception(
        'API Key Gemini belum diatur. Jalankan aplikasi dengan: '
        'flutter run --dart-define-from-file=env.json',
      );
    }

    // Hanya data agregat anonim (kepatuhan minimalisasi data UU PDP)
    final categorySummary = expenseByCategory.entries
        .map((e) => '- ${e.key}: Rp ${e.value.toStringAsFixed(0)}')
        .join('\n');

    final userPrompt = '''
Data Agregat Keuangan (Anonim):
- Total Pemasukan: Rp ${totalIncome.toStringAsFixed(0)}
- Total Pengeluaran: Rp ${totalExpense.toStringAsFixed(0)}
- Batas Anggaran Bulanan: Rp ${budgetLimit.toStringAsFixed(0)}
Rincian Pengeluaran per Kategori:
${categorySummary.isEmpty ? '- Belum ada pengeluaran' : categorySummary}

Pertanyaan Pengguna:
"$userQuestion"
''';

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent?key=$apiKey',
    );

    try {
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'system_instruction': {
                'parts': [
                  {'text': systemPrompt}
                ]
              },
              'contents': [
                {
                  'parts': [
                    {'text': userPrompt}
                  ]
                }
              ],
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['candidates'][0]['content']['parts'][0]['text'] as String;
      } else {
        throw Exception('Gagal menghubungi AI (Kode ${response.statusCode}).');
      }
    } on SocketException {
      throw Exception('Fitur AI membutuhkan koneksi internet.');
    } on TimeoutException {
      throw Exception('Permintaan AI timeout. Silakan coba lagi.');
    }
  }
}