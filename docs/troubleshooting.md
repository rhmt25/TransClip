# Pemecahan masalah

## Perangkat tidak saling terhubung
1. Pastikan keduanya di **Wi-Fi yang sama** dan sudah tergabung di grup yang sama (tab Perangkat di PC menunjukkan statusnya).
2. **Firewall Windows:** saat pertama jalan, pilih **Private network**. Bila terlanjur menolak: Windows Security, *Firewall*, *Allow an app*, centang TransClip untuk jaringan Private. Port yang dipakai: TCP 47820, UDP 47821.
3. **AP isolation / jaringan tamu:** sebagian router memblokir komunikasi antar perangkat. Matikan *AP isolation* atau pakai jaringan utama.
4. **Profil jaringan Publik:** ubah Wi-Fi ke *Private* di Windows (Settings, Network).
5. Kode pairing berlaku 2 menit. Bila ditolak, buat kode baru.

## HP berhenti menerima saat layar mati
Pengoptimal baterai (Doze, mode hemat merek tertentu) menghentikan layanan. Buka Pengaturan Android, Aplikasi, TransClip, Baterai, pilih **Tanpa batasan**. Pada beberapa merek (Xiaomi, Oppo, Vivo, Samsung) aktifkan juga *Mulai otomatis*.

## Xiaomi, POCO, Redmi (HyperOS/MIUI): sinkron berhenti setelah restart
1. Aktifkan **Mulai otomatis**: aplikasi *Keamanan*, *Izin*, *Mulai otomatis*, nyalakan TransClip (atau ketuk notifikasi *Agar TransClip tetap jalan di latar belakang*). Menunya tidak ada di halaman info aplikasi. Hanya toggle di layar itu yang tersimpan: nilai yang diubah lewat `adb appops` dikembalikan HyperOS saat aplikasi diperbarui. Setelah uninstall, toggle ini kembali mati.
2. Pengaturan, Aplikasi, TransClip, *Penghemat baterai*: **Tanpa batasan**. Di Recent Apps, tekan lama kartu TransClip lalu kunci dengan ikon gembok.
3. Bila Pengaturan Aksesibilitas menulis *Layanan ini tidak berfungsi*, sistem melepas layanan setelah aplikasi dimatikan. Beri izin sekali agar TransClip memasangnya ulang sendiri:
   `adb shell pm grant io.transclip.app android.permission.WRITE_SECURE_SETTINGS`
   Tanpa izin itu, matikan lalu nyalakan lagi layanannya secara manual.

## Aplikasi m-banking menolak dibuka ("aplikasi berbahaya")
Aplikasi bank memeriksa siapa yang memasang setiap layanan Aksesibilitas yang aktif dan hanya mempercayai Google Play. APK yang dipasang manual tercatat "dari sumber tidak dikenal", jadi TransClip ditandai walaupun isinya tidak berubah. Pasang ulang dengan installer tercatat Google Play (data dan pairing tetap ada):
- **Dari PC (adb):** klik dua kali `Update-TransClip.cmd` (menu untuk PC ini dan setiap HP yang terhubung USB), atau `.\scripts\install-android.ps1 -Serial <serial>` (atau `adb install -r -i com.android.vending TransClip-<ver>.apk`), lalu matikan dan nyalakan lagi layanan Aksesibilitas TransClip.
- **Tanpa PC:** pakai Shizuku dan installer yang bisa mengatur sumber pemasangan (mis. InstallerX/King Installer), pilih installer `com.android.vending`.

Cek hasilnya: `adb shell dumpsys package io.transclip.app | grep installerPackageName` harus menampilkan `com.android.vending`. Memasang APK lewat file manager atau browser mengembalikan status ini, jadi setiap update dipasang dengan cara yang sama.

## Bluetooth tidak tersambung otomatis
Pasangkan (pair) HP dengan PC di pengaturan Bluetooth sistem, sekali saja. Bluetooth hanya dipakai bila Wi-Fi putus atau berbeda jaringan; saat satu Wi-Fi, LAN yang dipakai.

## SmartScreen memperingatkan saat membuka .exe
File belum ditandatangani sertifikat code signing. Pilih *More info*, lalu *Run anyway*. Cocokkan SHA-256 file dengan `SHA256SUMS.txt`.

## Clipboard dari aplikasi tertentu tidak terkirim
- Aplikasi yang dijalankan sebagai Administrator tidak bisa dibaca proses biasa (UIPI).
- Pengelola sandi yang menandai isi clipboard sebagai sensitif sengaja tidak dikirim.

## Mengambil log
- **Windows:** Settings, tab Lanjutan, *Buka folder log* (`%LOCALAPPDATA%\TransClip\logs`). Naikkan level ke `debug` bila perlu.
- **Android:** `adb logcat -s TransClip`.
Log tidak berisi isi clipboard, kunci, atau nama file (di atas level debug).

## Lain-lain
- **Dua grup tercampur:** *Ganti Group Key* membuat kunci baru dan memutus perangkat yang dicabut.
- **Daemon macet:** `transclip.exe --quit`, lalu jalankan lagi.
