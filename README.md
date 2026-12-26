# Auva Mini (tahap 1)

Pemutar musik iPhone: file dari HP, cari dan putar dari YouTube Music, antrean.
Turunan dari Auvalys 5.0.0 (c) DAPZ.DEV, lisensi GPL-3.0 (lihat LICENSE).
Bukan aplikasi resmi Auvalys. Jalur YouTube tidak resmi dan bisa berhenti bekerja.

## 1. Unggah ke GitHub
1. Ekstrak zip ini.
2. Pasang GitHub Desktop (https://desktop.github.com) dan masuk.
3. File > Add local repository > pilih folder `auvamini` > "create a repository" > Publish repository.
   Pastikan folder tersembunyi `.github` ikut (GitHub Desktop otomatis menyertakannya).

## 2. Ambil file IPA
1. Di halaman repo, buka tab **Actions** > **Build IPA**.
2. Tunggu sampai centang hijau. Kalau merah, buka langkah yang gagal, salin pesan `error:` dan kirim ke Claude.
3. Di bagian **Artifacts**, unduh `AuvaMini-ipa`, lalu ekstrak sampai dapat `AuvaMini.ipa`.

Repo privat punya jatah menit Actions terbatas, dan menit macOS dihitung lebih mahal.
Jangan build berulang tanpa perlu.

## 3. Pasang ke iPhone (dari Windows)
1. Pasang iTunes (versi unduhan dari situs Apple) dan Sideloadly (https://sideloadly.io).
   Sideloadly meminta kata sandi Apple ID, jadi lebih aman memakai Apple ID khusus, bukan akun utama.
2. Sambungkan iPhone dengan kabel, pilih "Trust This Computer".
3. Seret `AuvaMini.ipa` ke Sideloadly, isi Apple ID, tekan Start.
4. Di iPhone: Settings > General > VPN & Device Management > percayai Apple ID itu.
5. Di iPhone: Settings > Privacy & Security > Developer Mode > aktifkan, lalu restart.

Dengan Apple ID gratis, ulangi langkah 3 tiap 7 hari (pasang di atas yang lama agar data tidak hilang).

## 4. Yang perlu diuji
- [ ] Tambah lagu dari HP lewat tombol + di tab File, lalu putar
- [ ] Cari lagu di tab Cari, lalu putar
- [ ] Musik tetap jalan saat layar terkunci
- [ ] Tombol play/pause/lanjut di layar kunci
- [ ] Geser baris untuk "Antrekan", atur urutan di tab Antrean
