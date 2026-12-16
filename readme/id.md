# DevSpace

[English](../README.md) · [Polski](pl.md) · [bahasa lain](../README.md)

**Biarkan ChatGPT, Claude, atau aplikasi AI lain bekerja di proyek-proyek di komputer Windows Anda sendiri.**

DevSpace adalah server MCP lokal kecil untuk Windows. Aplikasi AI Anda terhubung ke sana melalui terowongan publik, lalu dapat membaca, mencari, mengedit, dan menjalankan kode di folder lokal Anda. File tetap berada di komputer Anda, dan tidak ada yang diunggah ke layanan tambahan: DevSpace hanya membuka terowongan dan menjawab permintaan aplikasi AI.

![Jendela DevSpace, sedang berjalan](../docs/img/en-overview-dark.png)

## Daftar isi

- [Mulai cepat](#mulai-cepat)
- [Jendela](#jendela)
- [Pengaturan](#pengaturan)
- [Terowongan dan urutannya](#terowongan-dan-urutannya)
- [Menghubungkan ChatGPT, Claude, dan Gemini](#menghubungkan-chatgpt-claude-dan-gemini)
- [Yang dapat dilakukan AI](#yang-dapat-dilakukan-ai)
- [Keamanan](#keamanan)
- [Pembaruan](#pembaruan)
- [Pemecahan masalah](#pemecahan-masalah)
- [Membangun dari kode sumber](#membangun-dari-kode-sumber)

## Mulai cepat

1. Unduh `devspace-gui.exe` dari [Releases](https://github.com/snakex21/devspace-go/releases) dan letakkan di folder tersendiri, misalnya `C:\DevSpace`. `devspace.exe` adalah server yang sama tanpa jendela, untuk konsol.
2. Untuk alamat publik yang stabil, dapatkan akun [ngrok](https://ngrok.com) gratis. Letakkan `ngrok.exe` di folder `tools` di sebelah DevSpace, jalankan `ngrok config add-authtoken <your token>` sekali, dan salin domain statis gratis Anda (misalnya `name.ngrok-free.app`) dari dasbor ngrok.
3. Klik dua kali `devspace-gui.exe`. Pada saat pertama dijalankan, file `devspace.toml` berkomentar akan ditulis di sebelahnya, lalu server dan terowongan dijalankan.
4. Di **Pengaturan**, tambahkan folder proyek Anda dan tempelkan domain ngrok, lalu klik **Simpan** dan **Mulai ulang**.
5. Klik **Salin** di samping "Alamat server MCP" dan tambahkan alamat itu di aplikasi AI Anda (lihat [Menghubungkan](#menghubungkan-chatgpt-claude-dan-gemini)).

Tidak perlu penginstal dan tidak perlu baris perintah. Semua pengaturan ada di jendela dan di `devspace.toml`; keduanya tetap sinkron.

## Jendela

**Ringkasan** menampilkan:

- **Alamat server MCP**: alamat publik dengan jalur rahasia. Alamat ini disembunyikan sampai Anda mengklik **Tampilkan**; **Salin** menyalinnya;
- **Tunnel** yang sedang digunakan dan statusnya;
- **Alamat lokal** (`http://127.0.0.1:7676/mcp`) dan file pengaturan;
- **Mulai**, **Hentikan**, dan **Mulai ulang**, serta **Cara menghubungkan?**;
- **Log**: satu baris untuk setiap panggilan alat yang dilakukan AI (apa, di mana, hasil, dan waktunya), ditambah pesan koneksi dan galat. Saring dengan Semua / Alat / Koneksi / Galat, atau cari di dalamnya.

![Cara menghubungkan](../docs/img/en-help.png)

Jika DevSpace lain sudah berjalan di port yang sama (misalnya versi konsol), jendela akan memberi tahu dan menawarkan **Ambil alih** atau **Hanya lihat**.

DevSpace dapat dimulai bersama Windows (pintasan di folder Startup Anda) dan dapat berada di area notifikasi. Ikon baki menampilkan status, dan menunya memiliki Tampilkan, Salin alamat, Mulai ulang, dan Keluar.

## Pengaturan

![Pengaturan](../docs/img/en-settings-dark.png)

| Bagian | Yang Anda atur |
|---|---|
| Alamat lokal | Alamat dengar (`127.0.0.1` = hanya komputer ini, direkomendasikan) dan port (default `7676`). |
| Folder | Folder proyek yang boleh dibuka AI; yang pertama adalah default. **Akses di luar proyek**: Seluruh komputer (default), Folder yang tercantum, atau Hanya proyek. |
| Tampilan dan bahasa | 48 bahasa (atau bahasa Windows), tema Terang, Gelap, atau Sistem, dan seberapa rinci log. |
| Mulai | Mulai server dan terowongan saat jendela dibuka (default aktif); mulai bersama Windows; simpan ikon di area notifikasi. |
| Tunnel | Urutan terowongan, domain ngrok dan jalur `ngrok.exe`, alamat Cloudflare permanen dan tokennya, jalur rahasia. |
| Pembaruan | Periksa pembaruan, dan apakah memeriksa saat dimulai (paling banyak sekali sehari). |
| Pulihkan | **Pulihkan pengaturan default**: file saat ini disimpan sebagai `devspace.toml.bak-<date-time>`, dan jalur rahasia tetap kecuali Anda meminta yang baru. Setiap bagian juga memiliki tautan **Pulihkan default** sendiri. |

Perubahan disimpan dengan **Simpan**. Beberapa di antaranya (port, terowongan) berlaku setelah **Mulai ulang**; jendela akan memberi tahu Anda.

## Terowongan dan urutannya

Aplikasi AI berjalan di cloud, jadi ia memerlukan alamat HTTPS publik yang mengarah ke komputer Anda. DevSpace mencoba terowongan dari atas daftar dan menggunakan yang pertama berfungsi:

![Urutan terowongan](../docs/img/en-tunnels-dark.png)

| Terowongan | Alamat | Yang dibutuhkan |
|---|---|---|
| Alamat Cloudflare permanen | Hostname Anda sendiri, tidak pernah berubah | Domain di Cloudflare dan token terowongan dari Cloudflare Zero Trust; `cloudflared.exe` di folder `tools`. |
| **ngrok (direkomendasikan)** | Domain statis gratis Anda, tidak pernah berubah | Akun ngrok gratis, `ngrok.exe` di folder `tools`, authtoken yang disimpan dengan `ngrok config add-authtoken`, dan domain di Pengaturan. |
| Terowongan Cloudflare cepat | Acak, baru setiap kali dimulai | `cloudflared.exe` di folder `tools`. Tanpa akun. |
| pinggy | Acak, baru setiap kali dimulai | `ssh.exe` (bawaan Windows). Tanpa akun; sesi gratis dibatasi waktu. |

Alamat yang stabil itu penting: dengan alamat acak, Anda harus menempelkan alamat baru ke aplikasi AI setelah setiap kali dimulai ulang. Itulah sebabnya ngrok dengan domain statis gratis adalah pilihan yang direkomendasikan. Hilangkan centang pada terowongan untuk melewatinya, gunakan panah untuk mengubah urutan, atau atur `provider = 'off'` di `devspace.toml` agar DevSpace hanya berjalan lokal.

Ketika terowongan terputus (tidur, perubahan jaringan, batas penyedia), DevSpace menyadarinya dan terhubung lagi, beralih ke terowongan berikutnya jika perlu.

## Menghubungkan ChatGPT, Claude, dan Gemini

Salin **Alamat server MCP** dari jendela. Bentuknya seperti `https://name.ngrok-free.app/mcp/<secret>`. Tambahkan ke aplikasi AI Anda sebagai server MCP jarak jauh. DevSpace menggunakan transport Streamable HTTP dan tidak memerlukan masuk (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → aktifkan Developer mode, lalu Create → tempel alamatnya → Authentication: none.
- **Claude** (claude.ai atau aplikasi desktop): Settings → Connectors → Add custom connector → tempel alamatnya.
- **Gemini**: Gemini CLI terhubung ke server MCP (`"httpUrl"` di file `settings.json`-nya). Aplikasi web Gemini belum memiliki konektor kustom saat ini ditulis.

Nama menu di aplikasi AI dapat berbeda menurut versi dan bahasa.

DevSpace telah diuji dengan ChatGPT. Claude dan Gemini mengikuti standar MCP yang sama, tetapi belum diuji dengan DevSpace.

## Yang dapat dilakukan AI

AI membuka salah satu folder proyek Anda sebagai ruang kerja, lalu menggunakan alat-alat ini:

| Alat | Fungsinya |
|---|---|
| `open_workspace`, `open_default_workspace` | Membuka folder proyek (dan membaca `AGENTS.md` / `CLAUDE.md`-nya). |
| `read`, `write`, `edit` | Membaca file, menulisnya, dan mengubah bagian-bagiannya. |
| `mkdir`, `move`, `ls` | Membuat folder, memindahkan atau mengganti nama, dan membuat daftar. |
| `grep`, `glob` | Mencari isi dan nama file. |
| `bash`, `bash_jobs` | Menjalankan perintah (PowerShell secara default; cmd, pwsh, atau bash jika Anda memilih), juga perintah panjang di latar belakang, yang dapat dihentikan dari jendela. |

## Keamanan

- **Jalur rahasia.** Alamat publik berakhir dengan `/mcp/<secret>`. Permintaan melalui terowongan tanpanya menerima `404`. Ini menjaga orang asing yang menemukan alamat terowongan Anda. Perlakukan seluruh alamat seperti kata sandi. Jika bocor, klik **Buat baru** di Pengaturan dan tempel alamat baru ke aplikasi AI Anda.
- **Akses ke seluruh disk adalah default.** Dengan "Seluruh komputer", AI dapat membaca dan menulis folder mana pun di drive Anda, tidak hanya proyek yang terbuka. Penyimpanan kredensial (kunci SSH, kata sandi peramban, dan sejenisnya) serta pengaturan DevSpace sendiri selalu diblokir. Untuk membatasi akses, pilih **Folder yang tercantum** atau **Hanya proyek**. Setiap akses di luar proyek dicatat di `.devspace-state\outside-access.log`.
- **Perintah berjalan atas nama Anda.** Alat `bash` menjalankan perintah dengan hak akun Windows Anda. Hanya hubungkan aplikasi AI yang Anda percayai, dan awasi log.
- **Hanya lokal.** Dengan `provider = 'off'`, tidak ada yang dapat dijangkau dari luar; server mendengarkan di `127.0.0.1`.

## Pembaruan

**Pengaturan → Pembaruan → Periksa pembaruan** memeriksa [rilis GitHub](https://github.com/snakex21/devspace-go/releases) repositori ini. Dengan "Periksa saat DevSpace dimulai (paling banyak sekali sehari)" aktif (default), pemeriksaan dilakukan paling banyak sekali sehari dan hanya memberi tahu; tidak ada yang diinstal tanpa klik Anda.

**Unduh dan pasang** mengunduh `devspace-gui.exe`, `devspace.exe`, dan `SHA256SUMS`, lalu memeriksa kedua file terhadap sum-nya. Jika sum tidak cocok, tidak ada yang berubah. Setelah itu DevSpace ditutup, mengganti file-filenya, menyimpan file sebelumnya sebagai `.old`, dan dimulai lagi. **Yang baru** menampilkan catatan rilis. **Pulihkan versi sebelumnya** mengembalikan file `.old`.

`devspace.toml` dan folder `.devspace-state` Anda tidak tersentuh oleh pembaruan.

## Pemecahan masalah

| Masalah | Yang harus dilakukan |
|---|---|
| "Port 7676 is in use" | Program lain menggunakan port tersebut. Jendela menyebutkan namanya; pilih port lain di Pengaturan, atau tutup program lain. Jika itu DevSpace lain, gunakan Ambil alih. |
| Terowongan tidak mulai | Periksa log (filter Koneksi). Untuk ngrok: apakah `ngrok.exe` ada di `tools`, apakah authtoken sudah disimpan, apakah domainnya benar? DevSpace kemudian mencoba terowongan berikutnya. |
| Aplikasi AI tidak dapat terhubung | Salin ulang alamatnya (harus berakhir dengan jalur rahasia Anda), pastikan statusnya "Berjalan", dan terowongan menampilkan "ngrok — berjalan". Dengan terowongan acak, alamatnya berubah setiap kali dimulai. |
| Alamat berubah setelah dimulai ulang | Gunakan terowongan yang stabil: ngrok dengan domain statis, atau alamat Cloudflare permanen. |
| Pengaturan kacau | Pengaturan → Pulihkan → Pulihkan pengaturan default. File lama tetap tersimpan sebagai `devspace.toml.bak-...`. |
| DevSpace crash | Ia akan dimulai ulang sendiri, dan pada kesempatan berikutnya menampilkan laporan singkat. Log lengkapnya ada di `.devspace-state\logs`. |

## Membangun dari kode sumber

DevSpace 3 ditulis dalam [Zig](https://ziglang.org) 0.15.2 dan tidak memiliki dependensi lain.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` menjalankan kompilator tetap dari `tools\` (lihat [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Pengujian GUI dan ketahanan ada di `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md), dan [docs/RESILIENCE.md](../docs/RESILIENCE.md) menjelaskan desain dan hasil pengujian.

Versi sebelum 3.0 ditulis dalam Go. Kode itu ada di riwayat git (tag atau commit sebelum peralihan); DevSpace 3 membaca file `.devspace\config.json` lama sekali dan menulis `devspace.toml` darinya.

Lihat [NOTICE.md](../NOTICE.md) untuk lisensi bagian yang disertakan.
