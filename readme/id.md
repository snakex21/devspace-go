# DevSpace

**Biarkan ChatGPT, Claude atau aplikasi AI lain bekerja di proyek pada komputer Anda sendiri.**

DevSpace adalah server MCP lokal kecil untuk Windows (dengan jendela), dan untuk Linux serta macOS (program konsol, eksperimental). Aplikasi AI Anda terhubung ke server ini melalui terowongan publik, lalu dapat membaca, mencari, mengedit, dan menjalankan kode di folder lokal Anda. File tetap berada di komputer Anda dan tidak ada yang diunggah ke layanan tambahan: DevSpace hanya membuka terowongan dan menjawab permintaan dari aplikasi AI.

![Jendela DevSpace, sedang berjalan](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [bahasa lain](../README.md)

## Daftar isi

- [Mulai cepat](#mulai-cepat)
- [Linux dan macOS (eksperimental)](#linux-dan-macos-eksperimental)
- [Meningkatkan dari DevSpace 2.x](#meningkatkan-dari-devspace-2x)
- [Jendela](#jendela)
- [Pengaturan](#pengaturan)
- [Terowongan dan urutannya](#terowongan-dan-urutannya)
- [Menghubungkan ChatGPT, Claude dan Gemini](#menghubungkan-chatgpt-claude-dan-gemini)
- [Yang bisa dilakukan AI](#yang-bisa-dilakukan-ai)
- [Keamanan](#keamanan)
- [Pembaruan](#pembaruan)
- [Pemecahan masalah](#pemecahan-masalah)
- [Membangun dari sumber](#membangun-dari-sumber)

## Mulai cepat

1. Unduh `devspace-gui.exe` dari [Releases](https://github.com/snakex21/devspace-go/releases) dan letakkan di folder tersendiri, misalnya `C:\DevSpace`. `devspace.exe` adalah server yang sama tanpa jendela, untuk konsol.
2. Untuk alamat publik yang stabil, daftar akun ngrok gratis di [ngrok](https://ngrok.com). Letakkan `ngrok.exe` di folder `tools` di samping DevSpace, jalankan `ngrok config add-authtoken <your token>` sekali, dan salin domain statis gratis Anda (misalnya `name.ngrok-free.app`) dari dasbor ngrok.
3. Klik dua kali `devspace-gui.exe`. Pada kali pertama dijalankan, aplikasi ini menulis `devspace.toml` yang berisi komentar di sebelahnya, lalu menjalankan server dan terowongan.
4. Di **Pengaturan**, tambahkan folder proyek Anda dan tempelkan domain ngrok, lalu klik **Simpan** dan **Mulai ulang**.
5. Klik **Salin** di samping "Alamat server MCP" dan tambahkan alamat itu di aplikasi AI Anda (lihat [Menghubungkan](#menghubungkan-chatgpt-claude-dan-gemini)).

Tidak perlu penginstal atau baris perintah. Semua pengaturan ada di jendela dan di `devspace.toml`; keduanya tetap sinkron.

## Linux dan macOS (eksperimental)

Sejak 3.1 setiap rilis juga memiliki paket konsol: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) dan `devspace-macos-x64.tar.gz` (Intel). Ini adalah server yang sama dengan alat dan terowongan yang sama seperti `devspace.exe`, tanpa jendela: pengaturannya ada di `devspace.toml`. Paket-paket ini dibangun dan diuji otomatis di GitHub, tetapi belum banyak dipakai di komputer sungguhan, jadi silakan laporkan masalah yang Anda temukan.

1. Unduh paket untuk sistem Anda dan `SHA256SUMS` dari [Releases](https://github.com/snakex21/devspace-go/releases), periksa (`sha256sum -c SHA256SUMS --ignore-missing`, di macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`), lalu ekstrak: `tar -xzf devspace-linux-x64.tar.gz`.
2. Jalankan `cd devspace-linux-x64` dan, jika alat ekstraksi Anda menghilangkan izin eksekusi, jalankan `chmod +x devspace`. Di macOS program belum dinotarisasi; jika macOS menolak membukanya, jalankan `xattr -d com.apple.quarantine devspace` (hanya untuk file yang sumnya sudah Anda periksa).
3. Jalankan `./devspace`. Pada kali pertama dijalankan, program menulis `devspace.toml` yang berisi komentar ke `~/.config/devspace/` di Linux (atau `$XDG_CONFIG_HOME/devspace` jika diatur) atau `~/Library/Application Support/DevSpace/` di macOS, dengan statusnya di `.devspace-state` di sebelahnya, lalu menjalankan server dan terowongan. Untuk pemakaian portabel, letakkan `devspace.toml` di samping program: folder itu yang kemudian dipakai. `--config FILE` memilih file lain.
4. Program terowongan: pasang `ngrok` atau `cloudflared` (di `PATH` Anda) atau letakkan di folder `tools` di samping program atau di samping `devspace.toml`; pinggy memakai `ssh` (OpenSSH).
5. Ubah `devspace.toml` (folder proyek di bawah `[workspaces]`, domain ngrok di bawah `[tunnel.ngrok]`), lalu hentikan DevSpace dengan Ctrl+C dan jalankan lagi. Salin alamat server MCP dari kotak di konsol ke aplikasi AI Anda (lihat [Menghubungkan](#menghubungkan-chatgpt-claude-dan-gemini)).

Yang berbeda dari Windows:

- Alat `bash` menjalankan shell login Anda `bash -l` (atau `sh` jika tidak ada bash); PowerShell 7 (`pwsh`) dengan `shell = 'powershell'`.
- Akses seluruh disk juga memblokir keychain dan keyring (`~/Library/Keychains`, `~/.local/share/keyrings`), profil peramban, dan folder pengaturan DevSpace sendiri. `devspace.toml` dan file status hanya dapat dibaca oleh Anda.
- Ketika sebuah perintah dihentikan, semua yang dijalankannya ikut dihentikan, kecuali program yang sengaja keluar dari sesinya (daemon, `setsid`).
- Tidak ada pembaruan otomatis: unduh paket baru dan ganti programnya.
- Memulai bersama sistem tidak tersedia secara bawaan. Jika Anda menginginkannya, gunakan layanan pengguna systemd di Linux (`~/.config/systemd/user/devspace.service` dengan `ExecStart=/path/to/devspace` dan `Restart=on-failure`, lalu `systemctl --user enable --now devspace`) atau LaunchAgent dengan `KeepAlive` di macOS.

## Meningkatkan dari DevSpace 2.x

**DevSpace 3.0.0 dulu hanya untuk Windows.** Mulai dari 3.1, Linux dan macOS memiliki paket konsol di atas (eksperimental); Anda juga tetap bisa memakai DevSpace 2.x di sana.

1. Tutup DevSpace 2.x.
2. Letakkan `devspace-gui.exe` (dan `devspace.exe` jika Anda memakai konsol) di folder DevSpace lama Anda, atau di folder baru, lalu klik dua kali `devspace-gui.exe`.
3. **Tempelkan alamat baru di aplikasi AI Anda.** DevSpace 2.x tidak memiliki jalur rahasia, jadi alamat di aplikasi AI Anda berakhiran `/mcp` dan tidak lagi berfungsi melalui terowongan. Salin **Alamat server MCP** yang baru dari jendela (berakhiran `/mcp/<secret>`) dan ganti alamat lama di aplikasi AI: hapus konektor lama dan tambahkan yang baru dengan alamat ini.

Pengaturan Anda ikut terbawa: pada kali pertama dijalankan, DevSpace 3 membaca `.devspace\config.json` lama sekali (folder, port, mode akses, terowongan, domain ngrok) dan menulis `devspace.toml`. Folder `tools` (`ngrok.exe`, `cloudflared.exe`) dipakai seperti sebelumnya. Jika Anda memakai alamat Cloudflare permanen, arahkan ke port terowongan yang baru (lihat [Terowongan](#terowongan-dan-urutannya)).

## Jendela

**Ringkasan** menampilkan:

- **Alamat server MCP**: alamat publik dengan jalur rahasia. Alamat ini disembunyikan sampai Anda mengklik **Tampilkan**; **Salin** menyalinnya;
- **Tunnel** yang sedang dipakai dan statusnya;
- **Alamat lokal** (`http://127.0.0.1:7676/mcp`) dan file pengaturan;
- **Mulai**, **Hentikan** dan **Mulai ulang**, serta **Cara menghubungkan?**;
- **Log**: satu baris untuk setiap pemanggilan alat yang dilakukan AI (apa, di mana, hasil, dan waktu), ditambah pesan koneksi dan galat. Saring dengan Semua / Alat / Koneksi / Galat, atau cari di dalamnya.

![Cara menghubungkan](../docs/img/en-help.png)

Jika DevSpace lain sudah berjalan di port yang sama (misalnya versi konsol), jendela akan memberi tahu dan menawarkan **Ambil alih** atau **Hanya lihat**.

DevSpace dapat dimulai bersama Windows (pintasan di folder Startup) dan dapat berada di area notifikasi. Ikon baki menampilkan status, dan menunya memiliki Tampilkan, Salin alamat, Mulai ulang dan Keluar.

## Pengaturan

![Pengaturan](../docs/img/en-settings-dark.png)

| Bagian | Yang Anda atur |
|---|---|
| Alamat lokal | Alamat dengarkan (`127.0.0.1` = hanya komputer ini, disarankan) dan port (default `7676`). |
| Folder | Folder proyek yang boleh dibuka AI; yang pertama menjadi default. **Akses di luar proyek**: Seluruh komputer (default), Folder yang tercantum, atau Hanya proyek. |
| Tampilan dan bahasa | 47 bahasa (atau bahasa Windows), tema Terang, Gelap atau Sistem, seberapa rinci log-nya. |
| Mulai | Jalankan server dan terowongan saat jendela dibuka (default aktif); mulai bersama Windows; simpan ikon di area notifikasi. |
| Tunnel | Urutan terowongan, domain ngrok dan path `ngrok.exe`, alamat Cloudflare permanen beserta tokennya, jalur rahasia. |
| Pembaruan | Periksa pembaruan, dan apakah akan memeriksa saat mulai (paling banyak sekali sehari). |
| Pulihkan | **Pulihkan pengaturan default**: file saat ini disimpan sebagai `devspace.toml.bak-<tanggal-waktu>`, dan jalur rahasia tetap sama kecuali Anda meminta yang baru. Setiap bagian juga memiliki tautan **Pulihkan default** sendiri. |

Perubahan disimpan dengan **Simpan**. Beberapa di antaranya (port, terowongan) berlaku setelah **Mulai ulang**; jendela akan memberi tahu Anda.

## Terowongan dan urutannya

Aplikasi AI berjalan di cloud, sehingga ia memerlukan alamat HTTPS publik yang mengarah ke komputer Anda. DevSpace mencoba terowongan dari atas daftar dan memakai yang pertama berhasil:

![Urutan terowongan](../docs/img/en-tunnels-dark.png)

| Terowongan | Alamat | Yang dibutuhkan |
|---|---|---|
| Alamat Cloudflare permanen | Hostname Anda sendiri, tidak pernah berubah | Domain di Cloudflare dan token terowongan dari Cloudflare Zero Trust; `cloudflared.exe` di `tools`. Di Cloudflare, atur layanan terowongan ke `http://127.0.0.1:7677` (port lokal + 1). |
| **ngrok (disarankan)** | Domain statis gratis Anda, tidak pernah berubah | Akun ngrok gratis, `ngrok.exe` di `tools`, authtoken yang disimpan dengan `ngrok config add-authtoken`, dan domain di Pengaturan. |
| Terowongan Cloudflare cepat | Acak, baru setiap kali dijalankan | `cloudflared.exe` di `tools`. Tanpa akun. |
| pinggy | Acak, baru setiap kali dijalankan | `ssh.exe` (sudah ada di Windows). Tanpa akun; sesi gratis dibatasi waktu. |

Alamat yang stabil itu penting: dengan alamat acak, Anda harus menempelkan alamat baru di aplikasi AI setiap kali dimulai ulang. Itulah sebabnya ngrok dengan domain statis gratis adalah pilihan yang disarankan. Hilangkan centang pada terowongan untuk melewatinya, gunakan panah untuk mengubah urutan, atau atur `provider = 'off'` di `devspace.toml` agar DevSpace hanya berjalan secara lokal.

Ketika terowongan terputus (tidur, perubahan jaringan, batas penyedia), DevSpace mendeteksinya dan terhubung lagi, beralih ke terowongan berikutnya bila perlu.

## Menghubungkan ChatGPT, Claude dan Gemini

Salin **Alamat server MCP** dari jendela. Bentuknya seperti `https://name.ngrok-free.app/mcp/<secret>`. Tambahkan ke aplikasi AI Anda sebagai server MCP jarak jauh. DevSpace memakai transport Streamable HTTP dan tidak memerlukan masuk (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → aktifkan Developer mode, lalu Create → tempelkan alamat → Authentication: none.
- **Claude** (claude.ai atau aplikasi desktop): Settings → Connectors → Add custom connector → tempelkan alamat.
- **Gemini**: Gemini CLI terhubung ke server MCP (`"httpUrl"` di `settings.json`-nya). Aplikasi web Gemini belum memiliki konektor kustom saat panduan ini ditulis.

Nama menu di aplikasi AI dapat berbeda menurut versi dan bahasa.

DevSpace telah diuji dengan ChatGPT. Claude dan Gemini mengikuti standar MCP yang sama, tetapi belum diuji dengan DevSpace.

## Yang bisa dilakukan AI

AI membuka salah satu folder proyek Anda sebagai ruang kerja, lalu menggunakan alat-alat berikut:

| Alat | Fungsinya |
|---|---|
| `open_workspace`, `open_default_workspace` | Membuka folder proyek (dan membaca `AGENTS.md` / `CLAUDE.md`-nya). |
| `read`, `write`, `edit` | Membaca file, menulis file, mengubah bagian dari file. |
| `mkdir`, `move`, `ls` | Membuat folder, memindahkan atau mengganti nama, menampilkan daftar. |
| `grep`, `glob` | Mencari isi dan nama file. |
| `bash`, `bash_jobs` | Menjalankan perintah (PowerShell secara default; cmd, pwsh, atau bash jika Anda memilih), juga perintah yang panjang di latar belakang, yang dapat dihentikan dari jendela. |

## Keamanan

- **Jalur rahasia.** Alamat publik berakhiran `/mcp/<secret>`. Permintaan lewat terowongan tanpa itu mendapat `404`. Ini menjaga orang asing yang menemukan alamat terowongan Anda agar tidak bisa masuk. Perlakukan alamat lengkap seperti kata sandi. Jika bocor, klik **Buat baru** di Pengaturan dan tempelkan alamat baru di aplikasi AI.
- **Akses seluruh disk adalah default.** Dalam mode "Seluruh komputer", AI dapat membaca dan menulis folder mana pun di drive Anda, tidak hanya proyek yang terbuka. Penyimpanan kredensial (kunci SSH, kata sandi peramban, dan sejenisnya) serta pengaturan DevSpace sendiri selalu diblokir. Untuk membatasi akses, pilih **Folder yang tercantum** atau **Hanya proyek**. Setiap akses di luar proyek dicatat di `.devspace-state\outside-access.log`. Ini juga berarti AI dapat mengubah program yang dijalankan DevSpace (misalnya `tools\ngrok.exe`) dan menjalankan perintah dengan hak akun Anda, jadi gunakan mode ini hanya dengan aplikasi AI dan obrolan yang Anda percayai.
- **Lalu lintas terowongan memiliki port sendiri.** Terowongan meneruskan ke port terpisah di `127.0.0.1` (port lokal + 1, default `7677`). Apa pun yang tiba di sana dianggap berasal dari internet dan memerlukan jalur rahasia, apa pun isi header-nya. Port lokal hanya menjawab program di komputer ini; permintaan dari program terowongan, dengan header penerusan atau header `Host` yang berulang, ditolak atau diperlakukan sebagai jarak jauh. Port ini tidak pernah berpindah sendiri: jika sudah dipakai, DevSpace tidak akan berjalan dan akan menyebutkan program yang memakainya. Jendela dan konsol menampilkan port terowongan.
- **Rahasia milik DevSpace diblokir.** `devspace.toml` dan setiap salinannya (misalnya `devspace.toml.bak-...`), folder `.devspace-state`, dan `cloudflare-tunnel.json` tidak dapat dibaca atau diubah melalui alat berkas, di folder mana pun dan dalam mode akses apa pun.
- **Mematikan jalur rahasia** saat terowongan sudah diatur akan meminta konfirmasi, dan jendela menampilkan peringatan merah selama jalur itu tetap mati.
- **Perintah dijalankan atas nama Anda.** Alat `bash` menjalankan perintah dengan hak akun Windows Anda. Hanya hubungkan aplikasi AI yang Anda percaya, dan pantau log.
- **Hanya lokal.** Dengan `provider = 'off'`, tidak ada yang dapat dijangkau dari luar; server mendengarkan di `127.0.0.1`.

## Pembaruan

**Pengaturan → Pembaruan → Periksa pembaruan** memeriksa [rilis GitHub](https://github.com/snakex21/devspace-go/releases) repositori ini. Dengan "Periksa saat DevSpace dimulai (paling banyak sekali sehari)" aktif (default), pemeriksaan dilakukan paling banyak sekali sehari dan hanya memberi tahu; tidak ada yang dipasang tanpa klik Anda.

**Unduh dan pasang** mengunduh `devspace-gui.exe`, `devspace.exe` dan `SHA256SUMS`, lalu memeriksa kedua file itu dengan jumlah checksum-nya. Jika jumlahnya tidak cocok, tidak ada yang berubah. Jika cocok, DevSpace menutup diri, mengganti file-filenya, menyimpan file lama sebagai `.old`, dan berjalan lagi. **Yang baru** menampilkan catatan rilis. **Pulihkan versi sebelumnya** mengembalikan file `.old`.

`devspace.toml` dan folder `.devspace-state` tidak tersentuh oleh pembaruan. Di Linux dan macOS tidak ada pembaruan otomatis: unduh paket baru dari Releases.

## Pemecahan masalah

| Masalah | Yang harus dilakukan |
|---|---|
| "Port 7676 is in use" | Program lain memakai port itu. Jendela menyebutkan namanya; pilih port lain di Pengaturan, atau tutup program lain. Jika itu DevSpace lain, gunakan Ambil alih. |
| Terowongan tidak mulai | Periksa log (filter Koneksi). Untuk ngrok: apakah `ngrok.exe` ada di `tools`, apakah authtoken sudah disimpan, apakah domainnya benar? DevSpace kemudian mencoba terowongan berikutnya. |
| Aplikasi AI tidak bisa terhubung | Salin ulang alamatnya (harus berakhiran jalur rahasia Anda), pastikan statusnya "Berjalan", dan terowongan menampilkan "ngrok — berjalan". Dengan terowongan acak, alamat berubah setiap kali dimulai. |
| Alamat berubah setelah dimulai ulang | Gunakan terowongan yang stabil: ngrok dengan domain statis, atau alamat Cloudflare permanen. |
| Pengaturan kacau | Pengaturan → Pulihkan → Pulihkan pengaturan default. File lama tetap tersimpan sebagai `devspace.toml.bak-...`. |
| DevSpace crash | Ia akan mulai lagi sendiri, dan menampilkan laporan singkat pada kali berikutnya. Log lengkap ada di `.devspace-state\logs`. |

## Membangun dari sumber

DevSpace 3 ditulis dengan [Zig](https://ziglang.org) 0.15.2 dan tidak memiliki dependensi lain.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` menjalankan kompiler yang dipatok dari `tools\` (lihat [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI dan tes ketahanan ada di `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) dan [docs/RESILIENCE.md](../docs/RESILIENCE.md) menjelaskan desain dan hasil tes.

Versi sebelum 3.0 ditulis dengan Go. Kode itu ada di riwayat git (tag atau commit sebelum peralihan); DevSpace 3 membaca `.devspace\config.json` lama dari versi tersebut sekali dan menulis `devspace.toml` darinya.

Lihat [NOTICE.md](../NOTICE.md) untuk lisensi bagian yang disertakan.
