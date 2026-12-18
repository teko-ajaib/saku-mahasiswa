# management_keuangan_mahasiswa

Cara Instalasi & Menjalankan Aplikasi

1. Clone Repositori

git clone <URL_REPOSITORI_GITHUB_KELOMPOK>
cd <NAMA_FOLDER_PROYEK>


2. Pasang Dependensi Flutter

flutter pub get


3. Konfigurasi Gemini API Key (Wajib)

Demi keamanan, API Key Gemini tidak disimpan di dalam source code dan file env.json dikecualikan dari Git (.gitignore).

Buat file baru bernama env.json di folder paling luar (root) proyek (sejajar dengan pubspec.yaml), lalu isi dengan format berikut:

{
  "GEMINI_API_KEY": "MASUKKAN_GEMINI_API_KEY_ANDA_DI_SINI"
}


Catatan: Jangan pernah membagikan atau mengunggah file env.json ke repositori publik maupun LMS.

4. Jalankan Aplikasi

Pastikan emulator Android sudah menyala atau HP Android sudah terhubung via kabel USB, lalu jalankan perintah berikut (wajib menyertakan flag --dart-define-from-file):

flutter run --dart-define-from-file=env.json


5. Build File APK (Opsional)

Jika ingin membangun file .apk untuk dipasang langsung di HP Android:

flutter build apk --dart-define-from-file=env.json


File APK hasil build akan tersimpan di build/app/outputs/flutter-apk/app-release.apk.